package com.nyayasetu.dto;

import com.nyayasetu.model.AdvocateBooking;

import java.util.List;

public class BookingResponse {
    private String id;
    private String clientEmail;
    private String clientUserId;
    private String clientAlias;
    private String lawyerId;
    private String practiceArea;
    private String mode;
    private Long scheduledStartsAt;
    private Long scheduledEndsAt;
    private String status;
    private String clientNote;
    private Long acceptedAt;
    private Long completedAt;
    private Long cancelledAt;
    private String cancelledBy;
    private String cancellationReason;
    // Review item 1048: the server-decided price of this consultation, so both
    // sides render the same figure. Review item 1049: advocateName and the
    // decline fields let an advocate manage one consultation without joining
    // the advocate list on the client.
    private String advocateName;
    private Double appliedRatePerMinute;
    private Boolean freeFirstApplied;
    private String currency;
    private Long declinedAt;
    private String declinedBy;
    private Long version;
    private Long createdAt;
    private Long updatedAt;
    // Defects 1060 and 1064: a slot that has passed must not keep reading as
    // upcoming, so the response also carries a clock-derived view. status above
    // stays exactly what was stored, so a receipt never changes under the app.
    private boolean pastDue;
    private String effectiveStatus;

    /** A record that stores only a start still reports a slot end, using the
     *  platform's default consultation length. */
    private static final long DEFAULT_CONSULTATION_MILLIS = 30L * 60 * 1000;
    /** Statuses that still claim the consultation is ahead of us. */
    private static final List<String> OPEN_STATUSES =
        List.of("pending", "requested", "accepted", "confirmed");
    /** The status a booking reads as once its slot has ended unanswered. */
    private static final String STATUS_MISSED = "missed";

    public BookingResponse() {}

    public BookingResponse(AdvocateBooking booking) {
        this(booking, System.currentTimeMillis());
    }

    /** Defects 1060 and 1064: {@code nowMillis} pins the clock, so the
     *  derived view can be asserted without waiting for a slot to pass. */
    public BookingResponse(AdvocateBooking booking, long nowMillis) {
        this.id = booking.getId();
        this.clientEmail = booking.getClientEmail();
        this.clientUserId = booking.getClientUserId();
        this.clientAlias = booking.getClientAlias() != null ? booking.getClientAlias() : "";
        this.lawyerId = booking.getLawyerId();
        this.practiceArea = booking.getPracticeArea();
        this.mode = booking.getMode();
        this.scheduledStartsAt = booking.getScheduledStartsAt();
        this.scheduledEndsAt = scheduledEndFor(booking);
        this.status = booking.getStatus();
        this.clientNote = booking.getClientNote();
        this.acceptedAt = booking.getAcceptedAt();
        this.completedAt = booking.getCompletedAt();
        // Cancellation history is retained, so it is always reported; a booking
        // that was never cancelled simply carries zeros and empty strings.
        this.cancelledAt = booking.getCancelledAt() != null ? booking.getCancelledAt() : 0L;
        this.cancelledBy = booking.getCancelledBy() != null ? booking.getCancelledBy() : "";
        this.cancellationReason =
            booking.getCancellationReason() != null ? booking.getCancellationReason() : "";
        // The same treatment for the decline trail and the price: a booking that
        // was never declined, or was made before pricing was stored, still reports
        // a concrete zero or empty value rather than a null the app must guard.
        this.advocateName = booking.getAdvocateName() != null ? booking.getAdvocateName() : "";
        this.appliedRatePerMinute =
            booking.getAppliedRatePerMinute() != null ? booking.getAppliedRatePerMinute() : 0.0;
        this.freeFirstApplied = Boolean.TRUE.equals(booking.getFreeFirstApplied());
        this.currency = booking.getCurrency() != null && !booking.getCurrency().isBlank()
            ? booking.getCurrency()
            : "INR";
        this.declinedAt = booking.getDeclinedAt() != null ? booking.getDeclinedAt() : 0L;
        this.declinedBy = booking.getDeclinedBy() != null ? booking.getDeclinedBy() : "";
        this.version = booking.getVersion();
        this.createdAt = booking.getCreatedAt();
        this.updatedAt = booking.getUpdatedAt();

        // Defects 1060 and 1064: the only thing the clock can change is an open
        // status whose slot has already ended. completed, cancelled and declined
        // are final answers, keep their stored status and are not pastDue.
        String storedStatus = this.status != null ? this.status.trim().toLowerCase() : "";
        Long slotEnd = this.scheduledEndsAt != null && this.scheduledEndsAt > 0
            ? this.scheduledEndsAt
            : this.scheduledStartsAt;
        boolean missed = OPEN_STATUSES.contains(storedStatus)
            && slotEnd != null && slotEnd > 0 && slotEnd < nowMillis;
        this.pastDue = missed;
        this.effectiveStatus = missed ? STATUS_MISSED : this.status;
    }

    /** The slot end a stored record implies; a record with only a start time is
     *  read as a default-length consultation so the end is never missing. */
    private static Long scheduledEndFor(AdvocateBooking booking) {
        Long endsAt = booking.getScheduledEndsAt();
        if (endsAt != null && endsAt > 0) {
            return endsAt;
        }
        Long startsAt = booking.getScheduledStartsAt();
        if (startsAt != null && startsAt > 0) {
            return startsAt + DEFAULT_CONSULTATION_MILLIS;
        }
        return endsAt;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getClientEmail() { return clientEmail; }
    public void setClientEmail(String clientEmail) { this.clientEmail = clientEmail; }
    public String getClientUserId() { return clientUserId; }
    public void setClientUserId(String clientUserId) { this.clientUserId = clientUserId; }
    public String getClientAlias() { return clientAlias; }
    public void setClientAlias(String clientAlias) { this.clientAlias = clientAlias; }
    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public String getPracticeArea() { return practiceArea; }
    public void setPracticeArea(String practiceArea) { this.practiceArea = practiceArea; }
    public String getMode() { return mode; }
    public void setMode(String mode) { this.mode = mode; }
    public Long getScheduledStartsAt() { return scheduledStartsAt; }
    public void setScheduledStartsAt(Long scheduledStartsAt) { this.scheduledStartsAt = scheduledStartsAt; }
    public Long getScheduledEndsAt() { return scheduledEndsAt; }
    public void setScheduledEndsAt(Long scheduledEndsAt) { this.scheduledEndsAt = scheduledEndsAt; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public String getClientNote() { return clientNote; }
    public void setClientNote(String clientNote) { this.clientNote = clientNote; }
    public Long getAcceptedAt() { return acceptedAt; }
    public void setAcceptedAt(Long acceptedAt) { this.acceptedAt = acceptedAt; }
    public Long getCompletedAt() { return completedAt; }
    public void setCompletedAt(Long completedAt) { this.completedAt = completedAt; }
    public Long getCancelledAt() { return cancelledAt; }
    public void setCancelledAt(Long cancelledAt) { this.cancelledAt = cancelledAt; }
    public String getCancelledBy() { return cancelledBy; }
    public void setCancelledBy(String cancelledBy) { this.cancelledBy = cancelledBy; }
    public String getCancellationReason() { return cancellationReason; }
    public void setCancellationReason(String cancellationReason) { this.cancellationReason = cancellationReason; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
    public Double getAppliedRatePerMinute() { return appliedRatePerMinute; }
    public void setAppliedRatePerMinute(Double appliedRatePerMinute) { this.appliedRatePerMinute = appliedRatePerMinute; }
    public Boolean getFreeFirstApplied() { return freeFirstApplied; }
    public void setFreeFirstApplied(Boolean freeFirstApplied) { this.freeFirstApplied = freeFirstApplied; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
    public Long getDeclinedAt() { return declinedAt; }
    public void setDeclinedAt(Long declinedAt) { this.declinedAt = declinedAt; }
    public String getDeclinedBy() { return declinedBy; }
    public void setDeclinedBy(String declinedBy) { this.declinedBy = declinedBy; }
    public Long getVersion() { return version; }
    public void setVersion(Long version) { this.version = version; }
    public Long getCreatedAt() { return createdAt; }
    public void setCreatedAt(Long createdAt) { this.createdAt = createdAt; }
    public Long getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Long updatedAt) { this.updatedAt = updatedAt; }
    public boolean getPastDue() { return pastDue; }
    public void setPastDue(boolean pastDue) { this.pastDue = pastDue; }
    public String getEffectiveStatus() { return effectiveStatus; }
    public void setEffectiveStatus(String effectiveStatus) { this.effectiveStatus = effectiveStatus; }
}
