package com.nyayasetu.dto;

/**
 * A settlement request with the advocate attached (defect 1036).
 *
 * WithdrawalResponse is the advocate's own view and deliberately omits who the
 * request belongs to; an operator needs exactly that, so this is a separate
 * shape instead of widening the advocate-facing contract.
 */
public class AdminWithdrawalView {
    private String id;
    private String lawyerId;
    private String advocateUserId;
    private String advocateName;
    private String advocateEmail;
    private Double amount;
    private String currency;
    private String status;
    private String note;
    private Long requestedAt;
    private Long updatedAt;
    private Long reviewedAt;
    private String reviewedBy;
    private String reviewNote;
    private Boolean settled;

    public AdminWithdrawalView() {}

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public String getAdvocateUserId() { return advocateUserId; }
    public void setAdvocateUserId(String advocateUserId) { this.advocateUserId = advocateUserId; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
    public String getAdvocateEmail() { return advocateEmail; }
    public void setAdvocateEmail(String advocateEmail) { this.advocateEmail = advocateEmail; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public String getNote() { return note; }
    public void setNote(String note) { this.note = note; }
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
    public Boolean getSettled() { return settled; }
    public void setSettled(Boolean settled) { this.settled = settled; }
}
