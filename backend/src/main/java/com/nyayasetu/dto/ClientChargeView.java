package com.nyayasetu.dto;

/**
 * One line of a client's bill: what a consultation was supposed to cost and what
 * has been recorded as paid for it.
 *
 * Review item 1052: the rate comes from the booking's own appliedRatePerMinute,
 * which the server stored when the consultation was created, so a later change
 * to the advocate's advertised charges cannot rewrite an existing charge. A
 * consultation that was won as a free first session shows zero.
 */
public class ClientChargeView {
    private String bookingId;
    private String advocateId;
    private String advocateName;
    private String mode;
    private String status;
    private Long scheduledStartsAt;
    private int minutes;
    private double ratePerMinute;
    private double amount;
    private boolean freeFirstApplied;
    private String paymentStatus; // not_billable, unpaid, recorded
    private double paidAmount;
    private String paymentMethod;
    private String paymentReference;

    public ClientChargeView() {}

    public ClientChargeView(String bookingId, String advocateId, String advocateName, String mode, String status,
                            Long scheduledStartsAt, int minutes, double ratePerMinute, double amount,
                            boolean freeFirstApplied, String paymentStatus, double paidAmount,
                            String paymentMethod, String paymentReference) {
        this.bookingId = bookingId;
        this.advocateId = advocateId;
        this.advocateName = advocateName;
        this.mode = mode;
        this.status = status;
        this.scheduledStartsAt = scheduledStartsAt;
        this.minutes = minutes;
        this.ratePerMinute = ratePerMinute;
        this.amount = amount;
        this.freeFirstApplied = freeFirstApplied;
        this.paymentStatus = paymentStatus;
        this.paidAmount = paidAmount;
        this.paymentMethod = paymentMethod;
        this.paymentReference = paymentReference;
    }

    public String getBookingId() { return bookingId; }
    public void setBookingId(String bookingId) { this.bookingId = bookingId; }
    public String getAdvocateId() { return advocateId; }
    public void setAdvocateId(String advocateId) { this.advocateId = advocateId; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
    public String getMode() { return mode; }
    public void setMode(String mode) { this.mode = mode; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public Long getScheduledStartsAt() { return scheduledStartsAt; }
    public void setScheduledStartsAt(Long scheduledStartsAt) { this.scheduledStartsAt = scheduledStartsAt; }
    public int getMinutes() { return minutes; }
    public void setMinutes(int minutes) { this.minutes = minutes; }
    public double getRatePerMinute() { return ratePerMinute; }
    public void setRatePerMinute(double ratePerMinute) { this.ratePerMinute = ratePerMinute; }
    public double getAmount() { return amount; }
    public void setAmount(double amount) { this.amount = amount; }
    public boolean isFreeFirstApplied() { return freeFirstApplied; }
    public void setFreeFirstApplied(boolean freeFirstApplied) { this.freeFirstApplied = freeFirstApplied; }
    public String getPaymentStatus() { return paymentStatus; }
    public void setPaymentStatus(String paymentStatus) { this.paymentStatus = paymentStatus; }
    public double getPaidAmount() { return paidAmount; }
    public void setPaidAmount(double paidAmount) { this.paidAmount = paidAmount; }
    public String getPaymentMethod() { return paymentMethod; }
    public void setPaymentMethod(String paymentMethod) { this.paymentMethod = paymentMethod; }
    public String getPaymentReference() { return paymentReference; }
    public void setPaymentReference(String paymentReference) { this.paymentReference = paymentReference; }
}
