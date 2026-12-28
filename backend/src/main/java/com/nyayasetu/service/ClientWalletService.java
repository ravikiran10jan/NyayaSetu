package com.nyayasetu.service;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ClientChargeView;
import com.nyayasetu.dto.ClientWalletResponse;
import com.nyayasetu.dto.PaymentRecordResponse;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.ClientPayment;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.repository.BookingRepository;
import com.nyayasetu.repository.ClientPaymentRepository;
import com.nyayasetu.repository.LawyerRepository;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutionException;

/**
 * What a client owes for their consultations, and what they have recorded as paid.
 *
 * Review item 1052: the advocate side already had earnings and withdrawals, while
 * a client had no view of their own charges and nothing checked what a
 * consultation is supposed to cost. No payment gateway is integrated, so a
 * payment here is a RECORD of money paid outside the app; nothing is charged by
 * this service. The figures are never invented: each line is the booking's own
 * stored rate and duration, and the amount is re-checked against them.
 */
@Service
public class ClientWalletService {

    private static final String STATUS_ACCEPTED = "accepted";
    private static final String STATUS_COMPLETED = "completed";
    private static final String STATUS_CANCELLED = "cancelled";
    private static final String STATUS_DECLINED = "declined";

    private static final String PAYMENT_NOT_BILLABLE = "not_billable";
    private static final String PAYMENT_UNPAID = "unpaid";
    private static final String PAYMENT_RECORDED = "recorded";

    private static final String CURRENCY_INR = "INR";
    /** The only ways the team can currently receive money. */
    private static final Set<String> METHODS = Set.of("upi", "card", "netbanking", "cash", "other");
    /** A paisa of rounding is tolerated; anything else is a different figure. */
    private static final double AMOUNT_TOLERANCE = 0.01;
    private static final String PAYMENT_NOTICE =
            "No card or UPI payment is taken inside the app yet. Record a payment here once you have"
            + " paid the advocate, and keep the reference.";

    private final BookingRepository bookingRepository;
    private final LawyerRepository lawyerRepository;
    private final ClientPaymentRepository paymentRepository;
    private final AuditService auditService;

    public ClientWalletService(BookingRepository bookingRepository,
                               LawyerRepository lawyerRepository,
                               ClientPaymentRepository paymentRepository,
                               AuditService auditService) {
        this.bookingRepository = bookingRepository;
        this.lawyerRepository = lawyerRepository;
        this.paymentRepository = paymentRepository;
        this.auditService = auditService;
    }

    // ---------------------------------------------------------------- read

    public ClientWalletResponse getWallet(FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (principal == null) {
            throw new SecurityException("Sign in to view your consultations");
        }
        String uid = principal.getUid();
        String email = principal.getEmail();
        if ((uid == null || uid.isBlank()) && (email == null || email.isBlank())) {
            throw new SecurityException("Sign in to view your consultations");
        }

        Map<String, ClientPayment> payments = paymentsByBookingId(uid);
        // The advocate record is kept, not just the name: the rate fallback for
        // a booking with no frozen rate needs it (review item 1070).
        Map<String, Lawyer> lawyers = new HashMap<>();
        List<ClientChargeView> consultations = new ArrayList<>();
        double totalCharges = 0.0;
        double totalPaid = 0.0;

        for (AdvocateBooking booking : clientBookings(uid, email)) {
            ClientPayment payment = booking.getId() != null ? payments.get(booking.getId()) : null;
            ClientChargeView view = chargeView(booking, payment, lawyers);
            consultations.add(view);
            if (!PAYMENT_NOT_BILLABLE.equals(view.getPaymentStatus())) {
                totalCharges += view.getAmount();
            }
            totalPaid += view.getPaidAmount();
        }

        consultations.sort(Comparator.comparing(
                (ClientChargeView view) -> view.getScheduledStartsAt() != null
                        ? view.getScheduledStartsAt() : 0L).reversed());

        return new ClientWalletResponse(
                false,
                CURRENCY_INR,
                consultations,
                round2(totalCharges),
                round2(totalPaid),
                round2(totalCharges - totalPaid),
                PAYMENT_NOTICE);
    }

    /**
     * The caller's own consultations. The ownership rule is the one
     * BookingService.isOwningClient uses: the account uid is authoritative and the
     * account email is the fallback, compared case-insensitively.
     *
     * The lookup is the single-field client uid query the booking repository
     * offers (no composite index needed); the email test above is applied to what
     * it returns rather than opening a second query on bookings.
     */
    private List<AdvocateBooking> clientBookings(String uid, String email)
            throws ExecutionException, InterruptedException {
        List<AdvocateBooking> mine = new ArrayList<>();
        if (uid == null || uid.isBlank()) {
            return mine;
        }
        for (AdvocateBooking booking : bookingRepository.findByClientUserId(uid)) {
            if (!isSameClient(booking, email, uid)) {
                continue;
            }
            mine.add(booking);
        }
        return mine;
    }

    private Map<String, ClientPayment> paymentsByBookingId(String uid)
            throws ExecutionException, InterruptedException {
        Map<String, ClientPayment> byBooking = new HashMap<>();
        for (ClientPayment payment : paymentRepository.findByClientUserId(uid)) {
            if (payment.getBookingId() != null && !payment.getBookingId().isBlank()) {
                byBooking.put(payment.getBookingId(), payment);
            }
        }
        return byBooking;
    }

    private ClientChargeView chargeView(AdvocateBooking booking, ClientPayment payment,
                                        Map<String, Lawyer> lawyers)
            throws ExecutionException, InterruptedException {
        Lawyer lawyer = lawyerFor(booking, lawyers);
        int minutes = ConsultationPricing.durationMinutes(booking);
        boolean freeFirst = Boolean.TRUE.equals(booking.getFreeFirstApplied());
        double rate = ConsultationPricing.chargeRatePerMinute(booking, lawyer, freeFirst);
        double amount = ConsultationPricing.chargeAmount(minutes, rate, freeFirst);

        String status = booking.getStatus() != null ? booking.getStatus() : "";
        String paymentStatus;
        if (STATUS_CANCELLED.equals(status) || STATUS_DECLINED.equals(status)) {
            paymentStatus = PAYMENT_NOT_BILLABLE;
        } else if (payment != null) {
            paymentStatus = PAYMENT_RECORDED;
        } else {
            paymentStatus = PAYMENT_UNPAID;
        }

        return new ClientChargeView(
                booking.getId() != null ? booking.getId() : "",
                booking.getLawyerId() != null ? booking.getLawyerId() : "",
                advocateNameFor(booking, lawyer),
                booking.getMode() != null ? booking.getMode() : "",
                status,
                booking.getScheduledStartsAt(),
                minutes,
                rate,
                amount,
                freeFirst,
                paymentStatus,
                payment != null ? amountOf(payment) : 0.0,
                payment != null ? safe(payment.getMethod()) : "",
                payment != null ? safe(payment.getReference()) : "");
    }

    // ------------------------------------------------------------- record

    /**
     * Records a payment the client already made, after checking it against the
     * consultation. The checks are the point of the defect: without them any
     * amount could be filed against any booking, which is what left the client
     * side with no validation of what a consultation costs.
     *
     * @return null when the booking does not exist, so the controller answers 404
     */
    public PaymentRecordResponse recordPayment(FirebaseUserPrincipal principal, String bookingId, Double amount,
                                               String method, String reference)
            throws ExecutionException, InterruptedException {
        if (bookingId == null || bookingId.isBlank()) {
            throw new IllegalArgumentException("bookingId is required");
        }

        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }
        if (principal == null || !isSameClient(booking, principal.getEmail(), principal.getUid())) {
            throw new SecurityException("Not authorized to record a payment for this consultation");
        }

        String status = booking.getStatus() != null ? booking.getStatus() : "";
        if (!STATUS_COMPLETED.equals(status) && !STATUS_ACCEPTED.equals(status)) {
            throw new IllegalStateException("Only a confirmed consultation can be recorded as paid");
        }

        String cleanMethod = method != null ? method.trim().toLowerCase() : "";
        if (!METHODS.contains(cleanMethod)) {
            throw new IllegalArgumentException("method must be one of upi, card, netbanking, cash or other");
        }

        String cleanReference = reference != null ? reference.trim() : "";
        if (!"cash".equals(cleanMethod) && cleanReference.isEmpty()) {
            throw new IllegalArgumentException("A payment reference is required unless the method is cash");
        }

        double due = amountDueFor(booking);
        if (amount == null) {
            throw new IllegalArgumentException("amount is required");
        }
        if (Math.abs(amount - due) > AMOUNT_TOLERANCE) {
            throw new IllegalArgumentException("The amount must match the consultation charge of INR "
                    + money(due) + ", not INR " + money(amount));
        }

        if (paymentRepository.findByBookingId(bookingId) != null) {
            throw new IllegalStateException("A payment has already been recorded for this consultation");
        }

        long now = System.currentTimeMillis();
        ClientPayment payment = new ClientPayment();
        payment.setBookingId(bookingId);
        payment.setClientUserId(safe(principal.getUid()));
        payment.setClientEmail(safe(principal.getEmail()));
        payment.setAdvocateId(safe(booking.getLawyerId()));
        payment.setAmount(round2(amount));
        payment.setMethod(cleanMethod);
        payment.setReference(cleanReference);
        payment.setStatus(PAYMENT_RECORDED);
        payment.setRecordedAt(now);

        ClientPayment saved = paymentRepository.save(payment);
        auditService.logEvent(safe(principal.getUid()), safe(principal.getEmail()),
                "client_payment_recorded", "clientPayment", saved.getId(),
                "Payment of INR " + money(due) + " recorded for consultation " + safe(bookingId)
                        + " by " + cleanMethod);

        return new PaymentRecordResponse(saved);
    }

    // ------------------------------------------------------------- helpers

    /** Same rule as the booking service: uid first, then email case-insensitively. */
    private static boolean isSameClient(AdvocateBooking booking, String clientEmail, String clientUserId) {
        if (clientUserId != null && !clientUserId.isBlank() && clientUserId.equals(booking.getClientUserId())) {
            return true;
        }
        return clientEmail != null && !clientEmail.isBlank()
                && booking.getClientEmail() != null
                && booking.getClientEmail().trim().equalsIgnoreCase(clientEmail.trim());
    }

    /**
     * The amount this consultation costs the client, by the shared rule.
     *
     * The advocate record is resolved here because a booking made before the rate
     * was frozen on it has no applied rate, and the fallback is the advocate's
     * own advertised figure (review item 1070). Without it this returned 0 and
     * every recorded payment for such a consultation failed the amount check.
     */
    private double amountDueFor(AdvocateBooking booking)
            throws ExecutionException, InterruptedException {
        boolean freeFirst = Boolean.TRUE.equals(booking.getFreeFirstApplied());
        Lawyer lawyer = lawyerFor(booking, new HashMap<>());
        int minutes = ConsultationPricing.durationMinutes(booking);
        double rate = ConsultationPricing.chargeRatePerMinute(booking, lawyer, freeFirst);
        return ConsultationPricing.chargeAmount(minutes, rate, freeFirst);
    }

    /** The advocate record for this booking, read once per wallet build. */
    private Lawyer lawyerFor(AdvocateBooking booking, Map<String, Lawyer> cache)
            throws ExecutionException, InterruptedException {
        String advocateId = booking.getLawyerId();
        if (advocateId == null || advocateId.isBlank()) {
            return null;
        }
        if (cache.containsKey(advocateId)) {
            return cache.get(advocateId);
        }
        Lawyer lawyer = lawyerRepository.findById(advocateId);
        cache.put(advocateId, lawyer);
        return lawyer;
    }

    private static double amountOf(ClientPayment payment) {
        return payment.getAmount() != null ? round2(payment.getAmount()) : 0.0;
    }

    /**
     * The name the booking was created with, falling back to the advocate record
     * for consultations booked before the name was stored. Nothing is invented: an
     * unknown advocate stays blank.
     */
    private static String advocateNameFor(AdvocateBooking booking, Lawyer lawyer) {
        String stored = booking.getAdvocateName();
        if (stored != null && !stored.isBlank()) {
            return stored.trim();
        }
        return lawyer != null && lawyer.getName() != null ? lawyer.getName().trim() : "";
    }

    private static double round2(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    private static String money(double value) {
        return BigDecimal.valueOf(round2(value)).setScale(2, RoundingMode.HALF_UP).toPlainString();
    }

    private static String safe(String value) {
        return value != null ? value.trim() : "";
    }
}
