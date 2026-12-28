package com.nyayasetu.model;

import java.util.Map;

/**
 * One recorded payment by a client for one consultation.
 *
 * Review item 1052: no payment gateway is integrated, so this is a RECORD of
 * money that was paid outside the app (UPI, transfer, cash) and not a charge.
 * It lives in its own collection rather than on {@link AdvocateBooking} so the
 * rollout cannot disturb documents other code already reads and writes.
 */
public class ClientPayment {
    private String id;
    private String bookingId;
    private String clientUserId;
    private String clientEmail;
    private String advocateId;
    private Double amount;
    private String method; // upi, card, netbanking, cash, other
    private String reference;
    private String status; // recorded
    private Long recordedAt;

    public ClientPayment() {}

    public ClientPayment(Map<String, Object> map) {
        this.id = (String) map.get("id");
        this.bookingId = (String) map.get("bookingId");
        this.clientUserId = (String) map.get("clientUserId");
        this.clientEmail = (String) map.get("clientEmail");
        this.advocateId = (String) map.get("advocateId");
        Object paid = map.get("amount");
        this.amount = paid instanceof Number ? ((Number) paid).doubleValue() : null;
        this.method = (String) map.get("method");
        this.reference = (String) map.get("reference");
        this.status = (String) map.get("status");
        this.recordedAt = map.get("recordedAt") instanceof Number ? ((Number) map.get("recordedAt")).longValue() : null;
    }

    public Map<String, Object> toMap() {
        // Map.entry throws on null, so every field is defaulted here.
        return Map.ofEntries(
            Map.entry("id", id != null ? id : ""),
            Map.entry("bookingId", bookingId != null ? bookingId : ""),
            Map.entry("clientUserId", clientUserId != null ? clientUserId : ""),
            Map.entry("clientEmail", clientEmail != null ? clientEmail : ""),
            Map.entry("advocateId", advocateId != null ? advocateId : ""),
            Map.entry("amount", amount != null ? amount : 0.0),
            Map.entry("method", method != null ? method : ""),
            Map.entry("reference", reference != null ? reference : ""),
            Map.entry("status", status != null ? status : "recorded"),
            Map.entry("recordedAt", recordedAt != null ? recordedAt : 0L)
        );
    }

    // Getters and setters
    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getBookingId() { return bookingId; }
    public void setBookingId(String bookingId) { this.bookingId = bookingId; }
    public String getClientUserId() { return clientUserId; }
    public void setClientUserId(String clientUserId) { this.clientUserId = clientUserId; }
    public String getClientEmail() { return clientEmail; }
    public void setClientEmail(String clientEmail) { this.clientEmail = clientEmail; }
    public String getAdvocateId() { return advocateId; }
    public void setAdvocateId(String advocateId) { this.advocateId = advocateId; }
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
