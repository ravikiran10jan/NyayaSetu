package com.nyayasetu.dto;

import com.nyayasetu.model.ClientPayment;

/** The stored outcome of recording one client payment (Review item 1052). */
public class PaymentRecordResponse {
    private String bookingId;
    private Double amount;
    private String method;
    private String reference;
    private String status;
    private Long recordedAt;

    public PaymentRecordResponse() {}

    public PaymentRecordResponse(ClientPayment payment) {
        this.bookingId = payment.getBookingId();
        this.amount = payment.getAmount() != null ? payment.getAmount() : 0.0;
        this.method = payment.getMethod() != null ? payment.getMethod() : "";
        this.reference = payment.getReference() != null ? payment.getReference() : "";
        this.status = payment.getStatus() != null ? payment.getStatus() : "recorded";
        this.recordedAt = payment.getRecordedAt() != null ? payment.getRecordedAt() : 0L;
    }

    public String getBookingId() { return bookingId; }
    public void setBookingId(String bookingId) { this.bookingId = bookingId; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getMethod() { return method; }
    public void setMethod(String method) { this.method = method; }
    public String getReference() { return reference; }
    public void setReference(String reference) { this.reference = reference; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public Long getRecordedAt() { return recordedAt; }
    public void setRecordedAt(Long recordedAt) { this.recordedAt = recordedAt; }
}
