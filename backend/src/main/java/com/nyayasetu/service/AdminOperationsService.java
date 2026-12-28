package com.nyayasetu.service;

import com.nyayasetu.dto.AdminBookingView;
import com.nyayasetu.dto.AdminSummary;
import com.nyayasetu.dto.AdminUserSummary;
import com.nyayasetu.dto.AdminWithdrawalView;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.model.WalletWithdrawal;
import com.nyayasetu.repository.AdminOperationsRepository;
import com.nyayasetu.repository.LawyerRepository;
import com.nyayasetu.repository.WalletWithdrawalRepository;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutionException;

/**
 * The operations console behind /api/admin/** (defect 1036).
 *
 * Nothing here invents a figure: accounts, consultations and settlements are
 * read once through the Admin SDK and counted in Java, and the settled amounts
 * use the same arithmetic the advocate wallet shows so the two reconcile.
 */
@Service
public class AdminOperationsService {

    private static final String STATUS_REQUESTED = "REQUESTED";
    private static final String STATUS_APPROVED = "APPROVED";
    private static final String STATUS_REJECTED = "REJECTED";
    private static final String STATUS_PAID = "PAID";
    private static final String CURRENCY = "INR";
    private static final int DEFAULT_USER_LIMIT = 100;
    private static final int MAX_USER_LIMIT = 500;
    private static final int MAX_BOOKINGS = 500;
    private static final int MAX_NOTE_LENGTH = 500;

    private static final Set<String> KNOWN_WITHDRAWAL_STATUSES =
            Set.of(STATUS_REQUESTED, STATUS_APPROVED, STATUS_REJECTED, STATUS_PAID);

    /**
     * Withdrawal lifecycle. A request can be settled in one step, so an
     * operator who has already paid does not have to approve first; it can be
     * walked back out of APPROVED or REJECTED instead of being stuck; and
     * nothing can leave PAID because the money has already gone out.
     */
    private static final Map<String, Set<String>> ALLOWED_TRANSITIONS = Map.of(
            STATUS_REQUESTED, Set.of(STATUS_APPROVED, STATUS_REJECTED, STATUS_PAID),
            STATUS_APPROVED, Set.of(STATUS_PAID, STATUS_REJECTED),
            STATUS_REJECTED, Set.of(STATUS_REQUESTED),
            STATUS_PAID, Set.of());

    private final AdminOperationsRepository adminOperationsRepository;
    private final LawyerRepository lawyerRepository;
    private final WalletWithdrawalRepository withdrawalRepository;
    private final AuditService auditService;

    public AdminOperationsService(AdminOperationsRepository adminOperationsRepository,
                                  LawyerRepository lawyerRepository,
                                  WalletWithdrawalRepository withdrawalRepository,
                                  AuditService auditService) {
        this.adminOperationsRepository = adminOperationsRepository;
        this.lawyerRepository = lawyerRepository;
        this.withdrawalRepository = withdrawalRepository;
        this.auditService = auditService;
    }

    // ------------------------------------------------------------------ accounts

    /**
     * @param q     substring matched against email or name, case-insensitively
     *              and in Java because Firestore has no "contains" filter
     * @param limit default 100, clamped to 500
     */
    public List<AdminUserSummary> listUsers(String q, Integer limit)
            throws ExecutionException, InterruptedException {
        int cap = userLimit(limit);
        String needle = q == null ? "" : q.trim().toLowerCase(Locale.ROOT);
        List<AdminUserSummary> matching = new ArrayList<>();
        for (Map<String, Object> document : adminOperationsRepository.findAllUsers()) {
            AdminUserSummary user = toUserSummary(document);
            if (!needle.isEmpty() && !matches(needle, user)) {
                continue;
            }
            matching.add(user);
            if (matching.size() >= cap) {
                break;
            }
        }
        return matching;
    }

    private static int userLimit(Integer limit) {
        if (limit == null || limit <= 0) {
            return DEFAULT_USER_LIMIT;
        }
        return Math.min(limit, MAX_USER_LIMIT);
    }

    private static boolean matches(String needle, AdminUserSummary user) {
        String email = user.getEmail() == null ? "" : user.getEmail().toLowerCase(Locale.ROOT);
        String name = user.getName() == null ? "" : user.getName().toLowerCase(Locale.ROOT);
        return email.contains(needle) || name.contains(needle);
    }

    private static AdminUserSummary toUserSummary(Map<String, Object> document) {
        AdminUserSummary user = new AdminUserSummary();
        String uid = text(document.get("uid"));
        user.setUid(uid.isEmpty() ? text(document.get("id")) : uid);
        user.setName(text(document.get("name")));
        user.setEmail(text(document.get("email")));
        user.setPhone(text(document.get("phone")));
        user.setRole(text(document.get("role")));
        user.setIsVerified(Boolean.TRUE.equals(document.get("isVerified")));
        user.setLawyerId(text(document.get("lawyerId")));
        Object createdAt = document.get("createdAt");
        user.setCreatedAt(createdAt instanceof Number ? ((Number) createdAt).longValue() : null);
        return user;
    }

    private static String text(Object value) {
        if (value == null) {
            return "";
        }
        return String.valueOf(value).trim();
    }

    // ------------------------------------------------------------------ bookings

    /** Every consultation, newest first, capped at 500 and filtered in Java. */
    public List<AdminBookingView> listBookings(String status, String lawyerId, String mode)
            throws ExecutionException, InterruptedException {
        String wantedStatus = lower(status);
        String wantedLawyer = lower(lawyerId);
        String wantedMode = lower(mode);
        Map<String, String> lawyerNames = lawyerNames();

        List<AdvocateBooking> bookings = adminOperationsRepository.findAllBookings();
        bookings.sort(Comparator.comparingLong(AdminOperationsService::recencyKey).reversed());

        List<AdminBookingView> views = new ArrayList<>();
        for (AdvocateBooking booking : bookings) {
            if (!wantedStatus.isEmpty() && !wantedStatus.equals(lower(booking.getStatus()))) {
                continue;
            }
            if (!wantedLawyer.isEmpty() && !wantedLawyer.equals(lower(booking.getLawyerId()))) {
                continue;
            }
            if (!wantedMode.isEmpty() && !wantedMode.equals(lower(booking.getMode()))) {
                continue;
            }
            views.add(toBookingView(booking, lawyerNames.getOrDefault(booking.getLawyerId(), "")));
            if (views.size() >= MAX_BOOKINGS) {
                break;
            }
        }
        return views;
    }

    /** Newest first: creation time when the document has one, else the slot. */
    private static long recencyKey(AdvocateBooking booking) {
        Long createdAt = booking.getCreatedAt();
        if (createdAt != null && createdAt > 0) {
            return createdAt;
        }
        Long startsAt = booking.getScheduledStartsAt();
        return startsAt != null ? startsAt : 0L;
    }

    private static AdminBookingView toBookingView(AdvocateBooking booking, String lawyerName) {
        AdminBookingView view = new AdminBookingView();
        view.setId(booking.getId() != null ? booking.getId() : "");
        view.setClientUserId(booking.getClientUserId() != null ? booking.getClientUserId() : "");
        view.setClientEmail(booking.getClientEmail() != null ? booking.getClientEmail() : "");
        view.setClientAlias(booking.getClientAlias() != null ? booking.getClientAlias() : "");
        view.setLawyerId(booking.getLawyerId() != null ? booking.getLawyerId() : "");
        view.setLawyerName(lawyerName != null ? lawyerName : "");
        view.setPracticeArea(booking.getPracticeArea() != null ? booking.getPracticeArea() : "");
        view.setMode(booking.getMode() != null ? booking.getMode() : "");
        view.setStatus(booking.getStatus() != null ? booking.getStatus() : "");
        view.setScheduledStartsAt(booking.getScheduledStartsAt());
        view.setScheduledEndsAt(booking.getScheduledEndsAt());
        view.setAcceptedAt(booking.getAcceptedAt());
        view.setCompletedAt(booking.getCompletedAt());
        view.setClientNote(booking.getClientNote() != null ? booking.getClientNote() : "");
        view.setVersion(booking.getVersion());
        view.setCreatedAt(booking.getCreatedAt());
        view.setUpdatedAt(booking.getUpdatedAt());
        return view;
    }

    // --------------------------------------------------------------- withdrawals

    /** Every settlement request across all advocates, newest first. */
    public List<AdminWithdrawalView> listWithdrawals() throws ExecutionException, InterruptedException {
        Map<String, String> names = lawyerNames();
        List<WalletWithdrawal> withdrawals = adminOperationsRepository.findAllWithdrawals();
        withdrawals.sort(Comparator.comparingLong(AdminOperationsService::requestedKey).reversed());

        List<AdminWithdrawalView> views = new ArrayList<>();
        for (WalletWithdrawal withdrawal : withdrawals) {
            views.add(toWithdrawalView(withdrawal, names.getOrDefault(withdrawal.getLawyerId(), "")));
        }
        return views;
    }

    /**
     * Moves a request through its lifecycle and records who decided what.
     *
     * This is the only path that takes a request out of REQUESTED, which is why
     * paidOut used to be permanently zero: WalletWithdrawalRepository.update
     * existed but nothing called it.
     *
     * @return the updated record, or null when the id is unknown (the caller
     *         answers 404)
     * @throws IllegalArgumentException for an unknown target status or a
     *         transition the lifecycle does not allow (the caller answers 400)
     */
    public AdminWithdrawalView updateWithdrawalStatus(String id, String status, String reviewNote,
                                                      String reviewerEmail)
            throws ExecutionException, InterruptedException {
        String target = status == null ? "" : status.trim().toUpperCase(Locale.ROOT);
        if (!KNOWN_WITHDRAWAL_STATUSES.contains(target)) {
            throw new IllegalArgumentException(
                    "Invalid status. Must be APPROVED, REJECTED, PAID or REQUESTED");
        }

        WalletWithdrawal withdrawal = withdrawalRepository.findById(id);
        if (withdrawal == null) {
            return null;
        }

        String current = statusOf(withdrawal);
        if (current.equals(target)) {
            throw new IllegalArgumentException("This request is already " + current);
        }
        Set<String> allowed = ALLOWED_TRANSITIONS.getOrDefault(current, Set.of());
        if (!allowed.contains(target)) {
            throw new IllegalArgumentException(describeRefusal(current, target, allowed));
        }

        String note = reviewNote == null ? "" : reviewNote.trim();
        if (note.length() > MAX_NOTE_LENGTH) {
            note = note.substring(0, MAX_NOTE_LENGTH);
        }

        long now = System.currentTimeMillis();
        withdrawal.setStatus(target);
        withdrawal.setReviewNote(note);
        withdrawal.setReviewedAt(now);
        withdrawal.setReviewedBy(reviewerEmail != null ? reviewerEmail : "");
        withdrawal.setUpdatedAt(now);

        WalletWithdrawal saved = withdrawalRepository.update(withdrawal);

        auditService.logEvent(saved.getAdvocateUserId(), reviewerEmail,
                "withdrawal_" + target.toLowerCase(Locale.ROOT), "walletWithdrawal", saved.getId(),
                "Withdrawal request of INR " + formatAmount(amountOf(saved))
                        + " moved from " + current + " to " + target);

        return toWithdrawalView(saved, advocateName(saved.getLawyerId()));
    }

    private static String describeRefusal(String current, String target, Set<String> allowed) {
        String next = allowed.isEmpty()
                ? "no further change is allowed"
                : "allowed next status: " + String.join(" or ", allowed);
        return "Cannot move a " + current + " request to " + target + " (" + next + ")";
    }

    /** Legacy rows may carry a lower-case or missing status; REQUESTED is the default. */
    private static String statusOf(WalletWithdrawal withdrawal) {
        String status = withdrawal.getStatus();
        if (status == null || status.isBlank()) {
            return STATUS_REQUESTED;
        }
        return status.trim().toUpperCase(Locale.ROOT);
    }

    private static long requestedKey(WalletWithdrawal withdrawal) {
        Long requestedAt = withdrawal.getRequestedAt();
        if (requestedAt != null && requestedAt > 0) {
            return requestedAt;
        }
        Long updatedAt = withdrawal.getUpdatedAt();
        return updatedAt != null ? updatedAt : 0L;
    }

    private static AdminWithdrawalView toWithdrawalView(WalletWithdrawal withdrawal, String advocateName) {
        String status = statusOf(withdrawal);
        String email = withdrawal.getAdvocateEmail() != null ? withdrawal.getAdvocateEmail() : "";
        String name = advocateName != null ? advocateName.trim() : "";

        AdminWithdrawalView view = new AdminWithdrawalView();
        view.setId(withdrawal.getId() != null ? withdrawal.getId() : "");
        view.setLawyerId(withdrawal.getLawyerId() != null ? withdrawal.getLawyerId() : "");
        view.setAdvocateUserId(withdrawal.getAdvocateUserId() != null ? withdrawal.getAdvocateUserId() : "");
        view.setAdvocateName(name.isEmpty() ? (email.isEmpty() ? "-" : email) : name);
        view.setAdvocateEmail(email);
        view.setAmount(round2(amountOf(withdrawal)));
        view.setCurrency(CURRENCY);
        view.setStatus(status);
        view.setNote(withdrawal.getNote() != null ? withdrawal.getNote() : "");
        view.setRequestedAt(withdrawal.getRequestedAt());
        view.setUpdatedAt(withdrawal.getUpdatedAt());
        view.setReviewedAt(withdrawal.getReviewedAt());
        view.setReviewedBy(withdrawal.getReviewedBy() != null ? withdrawal.getReviewedBy() : "");
        view.setReviewNote(withdrawal.getReviewNote() != null ? withdrawal.getReviewNote() : "");
        view.setSettled(STATUS_PAID.equals(status));
        return view;
    }

    // ------------------------------------------------------------------- summary

    /** One object for the monitoring panel; four whole-collection reads, no indexes. */
    public AdminSummary summary() throws ExecutionException, InterruptedException {
        List<Map<String, Object>> users = adminOperationsRepository.findAllUsers();
        List<Lawyer> lawyers = lawyerRepository.findAll();
        List<AdvocateBooking> bookings = adminOperationsRepository.findAllBookings();
        List<WalletWithdrawal> withdrawals = adminOperationsRepository.findAllWithdrawals();

        Map<String, Integer> advocatesByStatus = new LinkedHashMap<>();
        for (String status : List.of("pending", "active", "rejected", "suspended")) {
            advocatesByStatus.put(status, 0);
        }
        Map<String, Lawyer> lawyersById = new LinkedHashMap<>();
        for (Lawyer lawyer : lawyers) {
            bump(advocatesByStatus, lawyer.getStatus());
            if (lawyer.getId() != null) {
                lawyersById.put(lawyer.getId(), lawyer);
            }
        }

        Map<String, Integer> bookingsByStatus = new LinkedHashMap<>();
        for (String status : List.of("requested", "accepted", "cancelled", "completed")) {
            bookingsByStatus.put(status, 0);
        }
        int completedConsultations = 0;
        double totalEarnings = 0.0;
        for (AdvocateBooking booking : bookings) {
            bump(bookingsByStatus, booking.getStatus());
            if (!"completed".equals(lower(booking.getStatus()))) {
                continue;
            }
            completedConsultations++;
            totalEarnings += earningsOf(booking, lawyersById.get(booking.getLawyerId()));
        }

        int pendingWithdrawals = 0;
        double pendingWithdrawalAmount = 0.0;
        int approvedWithdrawals = 0;
        double approvedWithdrawalAmount = 0.0;
        double totalWithdrawn = 0.0;
        for (WalletWithdrawal withdrawal : withdrawals) {
            double amount = amountOf(withdrawal);
            String status = statusOf(withdrawal);
            if (STATUS_REQUESTED.equals(status)) {
                pendingWithdrawals++;
                pendingWithdrawalAmount += amount;
            } else if (STATUS_APPROVED.equals(status)) {
                approvedWithdrawals++;
                approvedWithdrawalAmount += amount;
            } else if (STATUS_PAID.equals(status)) {
                totalWithdrawn += amount;
            }
        }

        AdminSummary summary = new AdminSummary();
        summary.setTotalUsers(users.size());
        summary.setTotalAdvocates(lawyers.size());
        summary.setAdvocatesByStatus(advocatesByStatus);
        summary.setTotalBookings(bookings.size());
        summary.setBookingsByStatus(bookingsByStatus);
        summary.setCompletedConsultations(completedConsultations);
        summary.setTotalEarningsAccrued(round2(totalEarnings));
        summary.setCurrency(CURRENCY);
        summary.setPendingWithdrawals(pendingWithdrawals);
        summary.setPendingWithdrawalAmount(round2(pendingWithdrawalAmount));
        summary.setApprovedWithdrawals(approvedWithdrawals);
        summary.setApprovedWithdrawalAmount(round2(approvedWithdrawalAmount));
        summary.setTotalWithdrawn(round2(totalWithdrawn));
        summary.setGeneratedAt(System.currentTimeMillis());
        return summary;
    }

    private static void bump(Map<String, Integer> counts, String status) {
        String key = status == null || status.isBlank() ? "unknown" : status.trim().toLowerCase(Locale.ROOT);
        counts.merge(key, 1, Integer::sum);
    }

    /** Billable minutes times the advocate's own rate, exactly as the wallet does. */
    private static double earningsOf(AdvocateBooking booking, Lawyer lawyer) {
        if (lawyer == null) {
            return 0.0;
        }
        // Same rule as the advocate wallet and the client's charge (review item
        // 1070), so the summary cannot report a total the Settlements list and
        // the wallets disagree with.
        int minutes = ConsultationPricing.durationMinutes(booking);
        double perMinute = ConsultationPricing.earningRatePerMinute(booking, lawyer);
        return ConsultationPricing.round2(minutes * perMinute);
    }

    // --------------------------------------------------------------------- utils

    private Map<String, String> lawyerNames() throws ExecutionException, InterruptedException {
        Map<String, String> names = new LinkedHashMap<>();
        for (Lawyer lawyer : lawyerRepository.findAll()) {
            if (lawyer.getId() != null) {
                names.put(lawyer.getId(), lawyer.getName() != null ? lawyer.getName() : "");
            }
        }
        return names;
    }

    private String advocateName(String lawyerId) throws ExecutionException, InterruptedException {
        if (lawyerId == null || lawyerId.isBlank()) {
            return "";
        }
        Lawyer lawyer = lawyerRepository.findById(lawyerId);
        return lawyer != null && lawyer.getName() != null ? lawyer.getName() : "";
    }

    private static String lower(String value) {
        return value == null ? "" : value.trim().toLowerCase(Locale.ROOT);
    }

    private static double amountOf(WalletWithdrawal withdrawal) {
        Double amount = withdrawal.getAmount();
        return amount != null ? amount : 0.0;
    }

    private static double round2(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    private static String formatAmount(double value) {
        return BigDecimal.valueOf(value).setScale(2, RoundingMode.HALF_UP).toPlainString();
    }
}
