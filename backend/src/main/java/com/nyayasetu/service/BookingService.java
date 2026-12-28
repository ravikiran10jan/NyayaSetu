package com.nyayasetu.service;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.BookingRequest;
import com.nyayasetu.dto.ConsultationPricingResponse;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.repository.BookingRepository;
import com.nyayasetu.repository.ClientProfileRepository;
import com.nyayasetu.repository.LawyerRepository;
import com.nyayasetu.repository.UserProfileRepository;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.concurrent.ExecutionException;

/**
 * Consultation bookings: creation, acceptance, completion, single-booking read,
 * cancellation and rescheduling.
 *
 * Authorisation always resolves the signed-in account to a stored
 * {@link Lawyer} first. A principal carries a Firebase uid and an email, while a
 * booking records a lawyer document id; comparing two of those different keys
 * (the accept/complete defect compared an email to a uid) denies every caller
 * silently. Every advocate check here therefore goes through
 * {@link #resolveCallerLawyer(FirebaseUserPrincipal)} and then compares lawyer id
 * to lawyer id.
 */
@Service
public class BookingService {

    /** A consultation may not start sooner than this from now. */
    private static final long MIN_LEAD_MILLIS = 15L * 60 * 1000;
    /** Nor be scheduled further ahead than this. */
    private static final long MAX_LEAD_MILLIS = 90L * 24 * 60 * 60 * 1000;
    /** Sanity bound on the length of a single consultation. */
    private static final long MAX_DURATION_MILLIS = 8L * 60 * 60 * 1000;
    /** Cancellation reason cap; longer text is truncated, not rejected. */
    private static final int MAX_REASON_LENGTH = 500;

    private static final String STATUS_REQUESTED = "requested";
    private static final String STATUS_ACCEPTED = "accepted";
    private static final String STATUS_DECLINED = "declined";
    private static final String STATUS_CANCELLED = "cancelled";
    private static final String STATUS_COMPLETED = "completed";

    /** The only currency this platform quotes in. */
    private static final String CURRENCY_INR = "INR";

    private final BookingRepository bookingRepository;
    private final LawyerRepository lawyerRepository;
    private final UserProfileRepository userProfileRepository;
    private final ClientProfileRepository clientProfileRepository;
    private final AuditService auditService;

    public BookingService(BookingRepository bookingRepository,
                          LawyerRepository lawyerRepository,
                          UserProfileRepository userProfileRepository,
                          ClientProfileRepository clientProfileRepository,
                          AuditService auditService) {
        this.bookingRepository = bookingRepository;
        this.lawyerRepository = lawyerRepository;
        this.userProfileRepository = userProfileRepository;
        this.clientProfileRepository = clientProfileRepository;
        this.auditService = auditService;
    }

    // ------------------------------------------------------------- creation

    public AdvocateBooking createBooking(BookingRequest request, String clientEmail, String clientUserId) 
            throws ExecutionException, InterruptedException {
        
        if (request.getLawyerId() == null || request.getLawyerId().trim().isEmpty()) {
            throw new IllegalArgumentException("lawyerId is required");
        }
        if (request.getScheduledStartsAt() == null || request.getScheduledEndsAt() == null) {
            throw new IllegalArgumentException("scheduledStartsAt and scheduledEndsAt are required (epoch millis)");
        }

        // Validate lawyer exists and is active
        Lawyer lawyer = lawyerRepository.findById(request.getLawyerId());
        if (lawyer == null) {
            throw new IllegalArgumentException("Lawyer not found");
        }
        if (!"active".equals(lawyer.getStatus())) {
            throw new IllegalArgumentException("Lawyer is not active");
        }

        validateSchedule(request.getScheduledStartsAt(), request.getScheduledEndsAt());

        // Check for slot conflicts
        List<AdvocateBooking> conflicts = bookingRepository.findConflictingBookings(
            request.getLawyerId(), 
            request.getScheduledStartsAt(), 
            request.getScheduledEndsAt()
        );
        if (!conflicts.isEmpty()) {
            throw new IllegalStateException("Time slot conflict: lawyer already has a booking in this time range");
        }

        long now = System.currentTimeMillis();

        // Review item 1048: the price is decided here, from the stored advocate
        // record and this client's own history with them. The app used to decide
        // the free first consultation from a cached advocate list, so turning it
        // on left the paid rates on screen and stored a booking with no charge.
        // Whatever freeFirstConsultation the client sends is ignored: the server
        // decides.
        PricingDecision pricing = decidePricing(lawyer, clientEmail, clientUserId);

        // Create booking
        AdvocateBooking booking = new AdvocateBooking();
        booking.setClientEmail(clientEmail);
        booking.setClientUserId(clientUserId);
        booking.setClientAlias(clientAliasFor(clientUserId));
        booking.setLawyerId(request.getLawyerId());
        String practiceArea = request.getPracticeArea();
        if (practiceArea == null || practiceArea.trim().isEmpty()) {
            java.util.List<String> areas = lawyer.getPracticeAreas();
            if (areas != null && !areas.isEmpty()) {
                practiceArea = String.join(", ", areas);
            }
        }
        booking.setPracticeArea(practiceArea != null ? practiceArea : "");
        booking.setMode(request.getMode());
        booking.setScheduledStartsAt(request.getScheduledStartsAt());
        booking.setScheduledEndsAt(request.getScheduledEndsAt());
        booking.setClientNote(request.getClientNote());
        booking.setStatus(STATUS_REQUESTED);
        // Review items 1048 and 1049: who the consultation is with and what it
        // costs are stored on the booking, so neither side has to re-derive them
        // from a profile that may have changed since.
        booking.setAdvocateName(nameOf(lawyer));
        booking.setCurrency(CURRENCY_INR);
        booking.setFreeFirstApplied(pricing.freeFirstEligible);
        booking.setAppliedRatePerMinute(pricing.rateFor(request.getMode()));
        booking.setVersion(1L);
        booking.setCreatedAt(now);
        booking.setUpdatedAt(now);

        booking = bookingRepository.save(booking);

        // Log audit event
        auditService.logEvent(safe(clientUserId), safe(clientEmail), "booking_created", "booking", 
                             booking.getId(), "Booking created for lawyer " + safe(lawyer.getName()));

        return booking;
    }

    // --------------------------------------------------------------- queries

    public List<AdvocateBooking> getClientBookings(String clientUserId) throws ExecutionException, InterruptedException {
        return bookingRepository.findByClientUserId(clientUserId);
    }

    public List<AdvocateBooking> getLawyerBookings(String lawyerId) throws ExecutionException, InterruptedException {
        return bookingRepository.findByLawyerId(lawyerId);
    }

    public AdvocateBooking getBookingById(String id) throws ExecutionException, InterruptedException {
        return bookingRepository.findById(id);
    }

    // --------------------------------------------------------------- pricing

    /**
     * What one consultation with this advocate costs the caller right now.
     *
     * Review item 1048: this is the authoritative answer for discovery, for the
     * booking screen and for the bill. Eligibility is the advocate's own
     * freeFirstConsultation flag plus the caller's own history with them, never
     * the app's cached copy of the advocate list.
     *
     * @return null when the advocate id is unknown, so the controller answers 404
     */
    public ConsultationPricingResponse getConsultationPricing(String advocateId, FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (advocateId == null || advocateId.trim().isEmpty()) {
            return null;
        }
        Lawyer lawyer = lawyerRepository.findById(advocateId);
        if (lawyer == null) {
            return null;
        }

        PricingDecision pricing = decidePricing(lawyer, emailOf(principal), uidOf(principal));
        return new ConsultationPricingResponse(
                lawyer.getId(),
                nameOf(lawyer),
                pricing.chatRate,
                pricing.callRate,
                pricing.hasRates(),
                pricing.freeFirstOffered,
                pricing.freeFirstEligible,
                pricing.reason,
                pricing.effectiveChatRate(),
                pricing.effectiveCallRate(),
                CURRENCY_INR);
    }

    /**
     * The one place a consultation's price is decided. The pricing endpoint and
     * booking creation both go through it, so the figure the client is shown and
     * the figure that is billed cannot drift apart.
     */
    private PricingDecision decidePricing(Lawyer lawyer, String clientEmail, String clientUserId)
            throws ExecutionException, InterruptedException {
        double chatRate = positiveRate(lawyer.getChatRatePerMinute());
        double callRate = positiveRate(lawyer.getCallRatePerMinute());
        boolean offered = Boolean.TRUE.equals(lawyer.getFreeFirstConsultation());
        boolean used = offered && hasPriorConsultation(lawyer.getId(), clientEmail, clientUserId);

        String reason;
        if (!offered) {
            reason = "This advocate does not offer a free first consultation.";
        } else if (used) {
            reason = "You have already used your free first consultation with this advocate.";
        } else {
            reason = "First consultation with this advocate is free.";
        }
        return new PricingDecision(chatRate, callRate, offered, offered && !used, reason);
    }

    /**
     * Whether this client has already consulted this advocate. Cancelled and
     * declined consultations do not count, because nothing was agreed; anything
     * else does, including one still requested or accepted, so a client cannot
     * keep two free consultations open at once.
     */
    private boolean hasPriorConsultation(String advocateId, String clientEmail, String clientUserId)
            throws ExecutionException, InterruptedException {
        if (advocateId == null || advocateId.isBlank()) {
            return false;
        }
        // One equality filter on the advocate (automatic index) and the ownership
        // and status test in Java, so no composite index has to be deployed.
        for (AdvocateBooking existing : bookingRepository.findByLawyerId(advocateId)) {
            if (STATUS_CANCELLED.equals(existing.getStatus()) || STATUS_DECLINED.equals(existing.getStatus())) {
                continue;
            }
            if (isSameClient(existing, clientEmail, clientUserId)) {
                return true;
            }
        }
        return false;
    }

    // ------------------------------------------------------ caller identity

    /**
     * The advocate profile behind the signed-in account, or {@code null} when the
     * account has none. This is the one place a caller becomes a lawyer.
     *
     * Primary link: {@code users/{uid}.lawyerId}, written by grantAdvocateRole
     * when an application is approved. Advocates approved before they registered
     * have no such field, so the fallback matches the account email against the
     * stored profiles case-insensitively - the same rule WalletService uses. Only
     * an active profile is returned, because only an active advocate may act on
     * consultations.
     */
    public Lawyer resolveCallerLawyer(FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (principal == null) {
            return null;
        }

        String linkedLawyerId = null;
        String uid = principal.getUid();
        if (uid != null && !uid.isBlank()) {
            try {
                linkedLawyerId = userProfileRepository.findLawyerId(uid);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            } catch (ExecutionException e) {
                // A profile read must never decide authorisation on its own: fall
                // through to the email match instead of failing the request.
                linkedLawyerId = null;
            }
        }
        if (linkedLawyerId != null) {
            Lawyer linked = lawyerRepository.findById(linkedLawyerId);
            if (linked != null && "active".equals(linked.getStatus())) {
                return linked;
            }
        }

        String email = principal.getEmail();
        if (email == null || email.isBlank()) {
            return null;
        }
        String wantedEmail = email.trim();
        for (Lawyer candidate : lawyerRepository.findAll()) {
            String candidateEmail = candidate.getEmail();
            if (candidateEmail == null || !candidateEmail.trim().equalsIgnoreCase(wantedEmail)) {
                continue;
            }
            if ("active".equals(candidate.getStatus())) {
                return candidate;
            }
        }
        return null;
    }

    /**
     * The advocate gate shared by accept, complete, cancel-by-advocate and the
     * single-booking read. The two refusals are deliberately different messages:
     * an account with no advocate profile cannot act at all, while a different
     * advocate is simply not the assignee. The decision itself is id-to-id.
     */
    private Lawyer requireAssignedAdvocate(AdvocateBooking booking, FirebaseUserPrincipal principal, String action)
            throws ExecutionException, InterruptedException {
        Lawyer caller = resolveCallerLawyer(principal);
        if (caller == null) {
            throw new SecurityException("No advocate profile found for this account");
        }
        if (booking.getLawyerId() == null || !booking.getLawyerId().equals(caller.getId())) {
            throw new SecurityException("Not authorized to " + action + " this booking");
        }
        return caller;
    }

    /** The client who booked it: account uid first, account email as a fallback. */
    private boolean isOwningClient(AdvocateBooking booking, FirebaseUserPrincipal principal) {
        if (principal == null) {
            return false;
        }
        return isSameClient(booking, principal.getEmail(), principal.getUid());
    }

    /**
     * The ownership rule itself, shared by the client-facing reads and by the
     * free first consultation test. The uid is authoritative; the email is the
     * fallback for a booking made before the uid was stored, and is compared
     * case-insensitively because two different people type it.
     */
    private static boolean isSameClient(AdvocateBooking booking, String clientEmail, String clientUserId) {
        if (clientUserId != null && !clientUserId.isBlank() && clientUserId.equals(booking.getClientUserId())) {
            return true;
        }
        return clientEmail != null && !clientEmail.isBlank()
                && booking.getClientEmail() != null
                && booking.getClientEmail().trim().equalsIgnoreCase(clientEmail.trim());
    }

    private boolean isAssignedAdvocate(AdvocateBooking booking, FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        Lawyer caller = resolveCallerLawyer(principal);
        return caller != null && caller.getId() != null && caller.getId().equals(booking.getLawyerId());
    }

    // ------------------------------------------------------------------ read

    /**
     * One booking, readable by the client who booked it and by the assigned
     * advocate. Anyone else gets a SecurityException; a missing id returns null
     * so the controller can answer 404.
     */
    public AdvocateBooking getBookingForCaller(String bookingId, FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }
        if (!isOwningClient(booking, principal) && !isAssignedAdvocate(booking, principal)) {
            throw new SecurityException("Not authorized to view this booking");
        }
        return booking;
    }

    // -------------------------------------------------- accept and complete

    public AdvocateBooking acceptBooking(String bookingId, FirebaseUserPrincipal principal) 
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }
        
        // Verify the caller is the advocate this booking was assigned to
        Lawyer lawyer = requireAssignedAdvocate(booking, principal, "accept");
        
        if (!STATUS_REQUESTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Booking can only be accepted when in requested status");
        }

        long now = System.currentTimeMillis();
        booking.setStatus(STATUS_ACCEPTED);
        booking.setAcceptedAt(now);
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        auditService.logEvent(safe(principal.getUid()), safe(lawyer.getEmail()), "booking_accepted", "booking", 
                             booking.getId(), "Booking accepted");

        return booking;
    }

    public AdvocateBooking completeBooking(String bookingId, FirebaseUserPrincipal principal) 
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }
        
        // Verify the caller is the advocate this booking was assigned to
        Lawyer lawyer = requireAssignedAdvocate(booking, principal, "complete");
        
        if (!STATUS_ACCEPTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Booking can only be completed when in accepted status");
        }
        
        Long startsAt = booking.getScheduledStartsAt();
        if (startsAt != null && startsAt > System.currentTimeMillis()) {
            throw new IllegalStateException("Cannot complete booking before scheduled start time");
        }

        long now = System.currentTimeMillis();
        booking.setStatus(STATUS_COMPLETED);
        booking.setCompletedAt(now);
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        auditService.logEvent(safe(principal.getUid()), safe(lawyer.getEmail()), "booking_completed", "booking", 
                             booking.getId(), "Booking completed");

        return booking;
    }

    // -------------------------------------------------- cancel / reschedule

    /**
     * Cancels a consultation without deleting it, so the history and the reason
     * survive. The client who booked it and the assigned advocate may both
     * cancel, and only while the booking is still requested or accepted.
     */
    public AdvocateBooking cancelBooking(String bookingId, FirebaseUserPrincipal principal, String reason)
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }

        Lawyer advocate = null;
        if (!isOwningClient(booking, principal)) {
            advocate = requireAssignedAdvocate(booking, principal, "cancel");
        }

        if (!STATUS_REQUESTED.equals(booking.getStatus()) && !STATUS_ACCEPTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Only a requested or accepted consultation can be cancelled");
        }

        long now = System.currentTimeMillis();
        String cancelledBy = actorEmail(principal, advocate, booking);

        booking.setStatus(STATUS_CANCELLED);
        booking.setCancelledAt(now);
        booking.setCancelledBy(cancelledBy);
        booking.setCancellationReason(cleanReason(reason));
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        auditService.logEvent(safe(principal != null ? principal.getUid() : null), safe(cancelledBy),
                             "booking_cancelled", "booking", booking.getId(),
                             booking.getCancellationReason().isEmpty()
                                     ? "Booking cancelled"
                                     : "Booking cancelled: " + booking.getCancellationReason());

        return booking;
    }

    /**
     * Moves a booking to a new slot at the client's request. The window and
     * conflict rules are the ones creation uses (the booking itself is excluded
     * from the overlap test), and the status drops back to requested so the
     * advocate re-accepts the new time.
     */
    public AdvocateBooking rescheduleBooking(String bookingId, FirebaseUserPrincipal principal,
                                             Long scheduledStartsAt, Long scheduledEndsAt)
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }

        if (!isOwningClient(booking, principal)) {
            throw new SecurityException("Only the client who booked this consultation can reschedule it");
        }

        if (!STATUS_REQUESTED.equals(booking.getStatus()) && !STATUS_ACCEPTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Only a requested or accepted consultation can be rescheduled");
        }

        validateSchedule(scheduledStartsAt, scheduledEndsAt);

        List<AdvocateBooking> conflicts = bookingRepository.findConflictingBookings(
            booking.getLawyerId(),
            scheduledStartsAt,
            scheduledEndsAt,
            booking.getId()
        );
        if (!conflicts.isEmpty()) {
            throw new IllegalStateException("Time slot conflict: lawyer already has a booking in this time range");
        }

        long now = System.currentTimeMillis();
        booking.setScheduledStartsAt(scheduledStartsAt);
        booking.setScheduledEndsAt(scheduledEndsAt);
        booking.setStatus(STATUS_REQUESTED);
        booking.setAcceptedAt(null);
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        auditService.logEvent(safe(principal.getUid()), safe(booking.getClientEmail()), "booking_rescheduled",
                             "booking", booking.getId(),
                             "Consultation moved to a new time and awaits advocate acceptance");

        return booking;
    }

    // ------------------------------------- advocate declines or moves a time

    /**
     * Review item 1049: an advocate declines a request they cannot take, with an
     * optional reason. Accept and complete already existed, but a request could
     * only be ignored, which left the client waiting for an answer that never
     * came.
     *
     * A decline is its own status rather than a cancellation: it happens before
     * the consultation was ever agreed, and because it is not a consultation the
     * client keeps their free first session with this advocate.
     */
    public AdvocateBooking declineBooking(String bookingId, FirebaseUserPrincipal principal, String reason)
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }

        Lawyer advocate = requireAssignedAdvocate(booking, principal, "decline");

        if (!STATUS_REQUESTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Only a requested consultation can be declined");
        }

        long now = System.currentTimeMillis();
        booking.setStatus(STATUS_DECLINED);
        booking.setDeclinedAt(now);
        booking.setDeclinedBy(advocateEmail(principal, advocate));
        booking.setCancellationReason(cleanReason(reason));
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        auditService.logEvent(safe(principal != null ? principal.getUid() : null), safe(booking.getDeclinedBy()),
                             "booking_declined", "booking", booking.getId(),
                             booking.getCancellationReason().isEmpty()
                                     ? "Booking declined by the advocate"
                                     : "Booking declined by the advocate: " + booking.getCancellationReason());

        return booking;
    }

    /**
     * Review item 1049: the advocate moves a consultation to a time they can
     * actually make. The window and conflict rules are the ones creation and the
     * client's own reschedule use, with this booking excluded from the overlap
     * test. The status drops back to requested and acceptedAt is cleared, so the
     * new time is visible on both sides instead of looking already agreed.
     */
    public AdvocateBooking rescheduleByAdvocate(String bookingId, FirebaseUserPrincipal principal,
                                                Long scheduledStartsAt, Long scheduledEndsAt, String reason)
            throws ExecutionException, InterruptedException {
        AdvocateBooking booking = bookingRepository.findById(bookingId);
        if (booking == null) {
            return null;
        }

        Lawyer advocate = requireAssignedAdvocate(booking, principal, "reschedule");

        if (!STATUS_REQUESTED.equals(booking.getStatus()) && !STATUS_ACCEPTED.equals(booking.getStatus())) {
            throw new IllegalStateException("Only a requested or accepted consultation can be rescheduled");
        }

        validateSchedule(scheduledStartsAt, scheduledEndsAt);

        List<AdvocateBooking> conflicts = bookingRepository.findConflictingBookings(
            booking.getLawyerId(),
            scheduledStartsAt,
            scheduledEndsAt,
            booking.getId()
        );
        if (!conflicts.isEmpty()) {
            throw new IllegalStateException("Time slot conflict: lawyer already has a booking in this time range");
        }

        long now = System.currentTimeMillis();
        booking.setScheduledStartsAt(scheduledStartsAt);
        booking.setScheduledEndsAt(scheduledEndsAt);
        booking.setStatus(STATUS_REQUESTED);
        booking.setAcceptedAt(null);
        booking.setUpdatedAt(now);
        booking.setVersion(nextVersion(booking));

        booking = bookingRepository.update(booking);

        String note = cleanReason(reason);
        auditService.logEvent(safe(principal.getUid()), safe(advocate.getEmail()),
                             "booking_rescheduled_by_advocate", "booking", booking.getId(),
                             note.isEmpty()
                                     ? "The advocate moved this consultation to a new time"
                                     : "The advocate moved this consultation to a new time: " + note);

        return booking;
    }

    // -------------------------------------------------------------- helpers

    /**
     * The slot rules shared by creation and rescheduling: at least 15 minutes of
     * notice, at most 90 days ahead, ending after it starts, and no longer than a
     * plausible single consultation.
     */
    private static void validateSchedule(Long scheduledStartsAt, Long scheduledEndsAt) {
        if (scheduledStartsAt == null || scheduledEndsAt == null) {
            throw new IllegalArgumentException("scheduledStartsAt and scheduledEndsAt are required (epoch millis)");
        }
        long now = System.currentTimeMillis();
        if (scheduledStartsAt < now + MIN_LEAD_MILLIS || scheduledStartsAt > now + MAX_LEAD_MILLIS) {
            throw new IllegalArgumentException("Scheduled time must be between 15 minutes and 90 days from now");
        }
        if (scheduledEndsAt <= scheduledStartsAt) {
            throw new IllegalArgumentException("End time must be after start time");
        }
        if (scheduledEndsAt - scheduledStartsAt > MAX_DURATION_MILLIS) {
            throw new IllegalArgumentException("A consultation cannot be longer than 8 hours");
        }
    }

    /** A negative or absent rate is no rate at all, never a discount. */
    private static double positiveRate(Double rate) {
        return rate != null && rate > 0 ? rate : 0.0;
    }

    private static String nameOf(Lawyer lawyer) {
        return lawyer.getName() != null ? lawyer.getName().trim() : "";
    }

    private static String emailOf(FirebaseUserPrincipal principal) {
        return principal != null ? principal.getEmail() : null;
    }

    private static String uidOf(FirebaseUserPrincipal principal) {
        return principal != null ? principal.getUid() : null;
    }

    /** The advocate declining is the record's own address, never a guess. */
    private static String advocateEmail(FirebaseUserPrincipal principal, Lawyer advocate) {
        if (advocate != null && advocate.getEmail() != null && !advocate.getEmail().isBlank()) {
            return advocate.getEmail().trim();
        }
        return principal != null && principal.getEmail() != null ? principal.getEmail().trim() : "";
    }

    /**
     * The client's own display name, so the advocate's consultation list says who
     * they are meeting. A profile read must never fail a booking, so an unreadable
     * profile simply leaves the alias empty.
     */
    private String clientAliasFor(String clientUserId) {
        if (clientUserId == null || clientUserId.isBlank()) {
            return "";
        }
        try {
            String alias = clientProfileRepository.findDisplayName(clientUserId);
            return alias != null ? alias : "";
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return "";
        } catch (ExecutionException e) {
            return "";
        }
    }

    private static Long nextVersion(AdvocateBooking booking) {
        Long version = booking.getVersion();
        return version != null ? version + 1 : 2L;
    }

    private static String cleanReason(String reason) {
        if (reason == null) {
            return "";
        }
        String clean = reason.trim();
        return clean.length() > MAX_REASON_LENGTH ? clean.substring(0, MAX_REASON_LENGTH) : clean;
    }

    private static String actorEmail(FirebaseUserPrincipal principal, Lawyer advocate, AdvocateBooking booking) {
        if (principal != null && principal.getEmail() != null && !principal.getEmail().isBlank()) {
            return principal.getEmail().trim();
        }
        if (advocate != null && advocate.getEmail() != null) {
            return advocate.getEmail();
        }
        return safe(booking.getClientEmail());
    }

    /** Audit rows are written with Map.entry, which rejects nulls. */
    private static String safe(String value) {
        return value != null ? value : "";
    }

    /**
     * What one consultation costs this caller, as decided above.
     *
     * The advertised rates are kept alongside the effective ones because the
     * profile keeps its list price while a free first consultation is on offer:
     * the screen shows Rs 0 for the eligible session and the paid rates for the
     * ones after it.
     */
    private static final class PricingDecision {

        private final double chatRate;
        private final double callRate;
        private final boolean freeFirstOffered;
        private final boolean freeFirstEligible;
        private final String reason;

        private PricingDecision(double chatRate, double callRate, boolean freeFirstOffered,
                               boolean freeFirstEligible, String reason) {
            this.chatRate = chatRate;
            this.callRate = callRate;
            this.freeFirstOffered = freeFirstOffered;
            this.freeFirstEligible = freeFirstEligible;
            this.reason = reason;
        }

        private boolean hasRates() {
            return chatRate > 0 || callRate > 0;
        }

        private double effectiveChatRate() {
            return freeFirstEligible ? 0.0 : chatRate;
        }

        private double effectiveCallRate() {
            return freeFirstEligible ? 0.0 : callRate;
        }

        /**
         * The rate a booking in this mode is stored with. A free first
         * consultation is stored as 0.0 so the receipt never depends on the rates
         * being read again later, and a mode with no rate of its own falls back to
         * the other one rather than billing nothing.
         */
        private double rateFor(String mode) {
            if (freeFirstEligible) {
                return 0.0;
            }
            boolean call = "call".equalsIgnoreCase(mode);
            double preferred = call ? callRate : chatRate;
            if (preferred > 0) {
                return preferred;
            }
            double other = call ? chatRate : callRate;
            return other > 0 ? other : 0.0;
        }
    }
}
