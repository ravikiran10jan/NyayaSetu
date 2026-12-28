package com.nyayasetu.model;

import java.util.Map;

public class AdvocateBooking {
    private String id;
    private String clientEmail;
    private String clientUserId;
    private String clientAlias;
    private String lawyerId;
    private String practiceArea;
    private String mode; // chat, call
    private Long scheduledStartsAt;
    private Long scheduledEndsAt;
    private String status; // requested, accepted, declined, cancelled, completed
    private String clientNote;
    private Long acceptedAt;
    private Long completedAt;
    private Long cancelledAt;
    private String cancelledBy;
    private String cancellationReason;
    // Review item 1048: the price of a consultation is decided and stored by the
    // server. appliedRatePerMinute is what this booking was priced at, so a later
    // change to the advocate's rates cannot rewrite an existing receipt, and
    // freeFirstApplied records that the free first consultation was used up.
    private Boolean freeFirstApplied;
    private Double appliedRatePerMinute;
    private String advocateName;
    private String currency;
    // Review item 1049: an advocate can decline a request outright, which is not
    // the same event as a cancellation and carries its own actor and time.
    private Long declinedAt;
    private String declinedBy;
    private Long version;
    private Long createdAt;
    private Long updatedAt;

    public AdvocateBooking() {}

    public AdvocateBooking(Map<String, Object> map) {
        this.id = (String) map.get("id");
        this.clientEmail = (String) map.get("clientEmail");
        this.clientUserId = (String) map.get("clientUserId");
        this.clientAlias = (String) map.get("clientAlias");
        this.lawyerId = (String) map.get("lawyerId");
        this.practiceArea = (String) map.get("practiceArea");
        this.mode = (String) map.get("mode");
        this.scheduledStartsAt = map.get("scheduledStartsAt") instanceof Number ? ((Number) map.get("scheduledStartsAt")).longValue() : null;
        this.scheduledEndsAt = map.get("scheduledEndsAt") instanceof Number ? ((Number) map.get("scheduledEndsAt")).longValue() : null;
        this.status = (String) map.get("status");
        this.clientNote = (String) map.get("clientNote");
        this.acceptedAt = map.get("acceptedAt") instanceof Number ? ((Number) map.get("acceptedAt")).longValue() : null;
        this.completedAt = map.get("completedAt") instanceof Number ? ((Number) map.get("completedAt")).longValue() : null;
        this.cancelledAt = map.get("cancelledAt") instanceof Number ? ((Number) map.get("cancelledAt")).longValue() : null;
        this.cancelledBy = (String) map.get("cancelledBy");
        this.cancellationReason = (String) map.get("cancellationReason");
        Object free = map.get("freeFirstApplied");
        this.freeFirstApplied = free instanceof Boolean ? (Boolean) free : null;
        Object appliedRate = map.get("appliedRatePerMinute");
        this.appliedRatePerMinute = appliedRate instanceof Number ? ((Number) appliedRate).doubleValue() : null;
        this.advocateName = (String) map.get("advocateName");
        this.currency = (String) map.get("currency");
        this.declinedAt = map.get("declinedAt") instanceof Number ? ((Number) map.get("declinedAt")).longValue() : null;
        this.declinedBy = (String) map.get("declinedBy");
        this.version = map.get("version") instanceof Number ? ((Number) map.get("version")).longValue() : null;
        this.createdAt = map.get("createdAt") instanceof Number ? ((Number) map.get("createdAt")).longValue() : null;
        this.updatedAt = map.get("updatedAt") instanceof Number ? ((Number) map.get("updatedAt")).longValue() : null;
    }

    public Map<String, Object> toMap() {
        // Map.entry throws on null, so every field is defaulted here; the fields
        // added for the free first consultation and the decline follow the same
        // rule so a document written by an older build still round-trips.
        return Map.ofEntries(
            Map.entry("id", id != null ? id : ""),
            Map.entry("clientEmail", clientEmail != null ? clientEmail : ""),
            Map.entry("clientUserId", clientUserId != null ? clientUserId : ""),
            Map.entry("clientAlias", clientAlias != null ? clientAlias : ""),
            Map.entry("lawyerId", lawyerId != null ? lawyerId : ""),
            Map.entry("practiceArea", practiceArea != null ? practiceArea : ""),
            Map.entry("mode", mode != null ? mode : "chat"),
            Map.entry("scheduledStartsAt", scheduledStartsAt != null ? scheduledStartsAt : 0L),
            Map.entry("scheduledEndsAt", scheduledEndsAt != null ? scheduledEndsAt : 0L),
            Map.entry("status", status != null ? status : "requested"),
            Map.entry("clientNote", clientNote != null ? clientNote : ""),
            Map.entry("acceptedAt", acceptedAt != null ? acceptedAt : 0L),
            Map.entry("completedAt", completedAt != null ? completedAt : 0L),
            Map.entry("cancelledAt", cancelledAt != null ? cancelledAt : 0L),
            Map.entry("cancelledBy", cancelledBy != null ? cancelledBy : ""),
            Map.entry("cancellationReason", cancellationReason != null ? cancellationReason : ""),
            Map.entry("freeFirstApplied", freeFirstApplied != null ? freeFirstApplied : false),
            Map.entry("appliedRatePerMinute", appliedRatePerMinute != null ? appliedRatePerMinute : 0.0),
            Map.entry("advocateName", advocateName != null ? advocateName : ""),
            Map.entry("currency", currency != null ? currency : "INR"),
            Map.entry("declinedAt", declinedAt != null ? declinedAt : 0L),
            Map.entry("declinedBy", declinedBy != null ? declinedBy : ""),
            Map.entry("version", version != null ? version : 1L),
            Map.entry("createdAt", createdAt != null ? createdAt : 0L),
            Map.entry("updatedAt", updatedAt != null ? updatedAt : 0L)
        );
    }

    // Getters and setters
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
    public Boolean getFreeFirstApplied() { return freeFirstApplied; }
    public void setFreeFirstApplied(Boolean freeFirstApplied) { this.freeFirstApplied = freeFirstApplied; }
    public Double getAppliedRatePerMinute() { return appliedRatePerMinute; }
    public void setAppliedRatePerMinute(Double appliedRatePerMinute) { this.appliedRatePerMinute = appliedRatePerMinute; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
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
}
