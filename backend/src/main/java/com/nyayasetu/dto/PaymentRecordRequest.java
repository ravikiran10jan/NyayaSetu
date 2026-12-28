package com.nyayasetu.dto;

/**
 * A client recording a payment they already made for one consultation.
 *
 * Review item 1052: nothing is charged here. The server checks the booking, the
 * method, the reference and the amount against what the consultation is supposed
 * to cost before it keeps the record.
 */
public class PaymentRecordRequest {
    private String bookingId;
    private Double amount;
    private String method;
    private String reference;

    public PaymentRecordRequest() {}

    public String getBookingId() { return bookingId; }
    public void setBookingId(String bookingId) { this.bookingId = bookingId; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getMethod() { return method; }
    public void setMethod(String method) { this.method = method; }
    public String getReference() { return reference; }
    public void setReference(String reference) { this.reference = reference; }
}
