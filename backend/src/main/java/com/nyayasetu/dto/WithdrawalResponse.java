package com.nyayasetu.dto;

import com.nyayasetu.model.WalletWithdrawal;

public class WithdrawalResponse {
    private String id;
    private String lawyerId;
    private Double amount;
    private String status;
    private String note;
    private Long requestedAt;
    private Long reviewedAt;
    private String reviewedBy;
    private String reviewNote;

    public WithdrawalResponse() {}

    public WithdrawalResponse(WalletWithdrawal withdrawal) {
        this.id = withdrawal.getId();
        this.lawyerId = withdrawal.getLawyerId();
        this.amount = withdrawal.getAmount();
        this.status = withdrawal.getStatus();
        this.note = withdrawal.getNote();
        this.requestedAt = withdrawal.getRequestedAt();
        this.reviewedAt = withdrawal.getReviewedAt();
        this.reviewedBy = withdrawal.getReviewedBy();
        this.reviewNote = withdrawal.getReviewNote();
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public String getNote() { return note; }
    public void setNote(String note) { this.note = note; }
    public Long getRequestedAt() { return requestedAt; }
    public void setRequestedAt(Long requestedAt) { this.requestedAt = requestedAt; }
    public Long getReviewedAt() { return reviewedAt; }
    public void setReviewedAt(Long reviewedAt) { this.reviewedAt = reviewedAt; }
    public String getReviewedBy() { return reviewedBy; }
    public void setReviewedBy(String reviewedBy) { this.reviewedBy = reviewedBy; }
    public String getReviewNote() { return reviewNote; }
    public void setReviewNote(String reviewNote) { this.reviewNote = reviewNote; }
}
