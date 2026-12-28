package com.nyayasetu.model;

import java.util.Map;

/**
 * An advocate's request to withdraw wallet earnings.
 *
 * This is a request tracker only. The backend never moves money: a request is
 * stored as REQUESTED for manual review and can later be marked APPROVED,
 * REJECTED or PAID by an operator.
 */
public class WalletWithdrawal {
    private String id;
    private String lawyerId;
    private String advocateUserId;
    private String advocateEmail;
    private Double amount;
    private String note;
    private String status; // REQUESTED, APPROVED, REJECTED, PAID
    private Long requestedAt;
    private Long updatedAt;
    private Long reviewedAt;
    private String reviewedBy;
    private String reviewNote;

    public WalletWithdrawal() {}

    public WalletWithdrawal(Map<String, Object> map) {
        this.id = (String) map.get("id");
        this.lawyerId = (String) map.get("lawyerId");
        this.advocateUserId = (String) map.get("advocateUserId");
        this.advocateEmail = (String) map.get("advocateEmail");
        Object amt = map.get("amount");
        this.amount = amt instanceof Number ? ((Number) amt).doubleValue() : null;
        this.note = (String) map.get("note");
        this.status = (String) map.get("status");
        this.requestedAt = asLong(map.get("requestedAt"));
        this.updatedAt = asLong(map.get("updatedAt"));
        this.reviewedAt = asLong(map.get("reviewedAt"));
        this.reviewedBy = (String) map.get("reviewedBy");
        this.reviewNote = (String) map.get("reviewNote");
    }

    private static Long asLong(Object value) {
        return value instanceof Number ? ((Number) value).longValue() : null;
    }

    public Map<String, Object> toMap() {
        // Map.entry rejects nulls, so every field is defaulted: a partially
        // filled request must never fail to persist.
        return Map.ofEntries(
            Map.entry("id", id != null ? id : ""),
            Map.entry("lawyerId", lawyerId != null ? lawyerId : ""),
            Map.entry("advocateUserId", advocateUserId != null ? advocateUserId : ""),
            Map.entry("advocateEmail", advocateEmail != null ? advocateEmail : ""),
            Map.entry("amount", amount != null ? amount : 0.0),
            Map.entry("note", note != null ? note : ""),
            Map.entry("status", status != null ? status : "REQUESTED"),
            Map.entry("requestedAt", requestedAt != null ? requestedAt : 0L),
            Map.entry("updatedAt", updatedAt != null ? updatedAt : 0L),
            Map.entry("reviewedAt", reviewedAt != null ? reviewedAt : 0L),
            Map.entry("reviewedBy", reviewedBy != null ? reviewedBy : ""),
            Map.entry("reviewNote", reviewNote != null ? reviewNote : "")
        );
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public String getAdvocateUserId() { return advocateUserId; }
    public void setAdvocateUserId(String advocateUserId) { this.advocateUserId = advocateUserId; }
    public String getAdvocateEmail() { return advocateEmail; }
    public void setAdvocateEmail(String advocateEmail) { this.advocateEmail = advocateEmail; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getNote() { return note; }
    public void setNote(String note) { this.note = note; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public Long getRequestedAt() { return requestedAt; }
    public void setRequestedAt(Long requestedAt) { this.requestedAt = requestedAt; }
    public Long getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Long updatedAt) { this.updatedAt = updatedAt; }
    public Long getReviewedAt() { return reviewedAt; }
    public void setReviewedAt(Long reviewedAt) { this.reviewedAt = reviewedAt; }
    public String getReviewedBy() { return reviewedBy; }
    public void setReviewedBy(String reviewedBy) { this.reviewedBy = reviewedBy; }
    public String getReviewNote() { return reviewNote; }
    public void setReviewNote(String reviewNote) { this.reviewNote = reviewNote; }
}
