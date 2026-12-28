package com.nyayasetu.dto;

/** One completed consultation as an advocate's revenue line. */
public class WalletTransactionResponse {
    private String bookingId;
    private String reference;
    private Long date;
    private String clientName;
    private String mode;
    private String practiceArea;
    private Integer durationMinutes;
    private Double ratePerMinute;
    private Double amount;
    private String status;

    public WalletTransactionResponse() {}

    public WalletTransactionResponse(String bookingId, String reference, Long date,
                                     String clientName, String mode, String practiceArea,
                                     Integer durationMinutes, Double ratePerMinute,
                                     Double amount, String status) {
        this.bookingId = bookingId;
        this.reference = reference;
        this.date = date;
        this.clientName = clientName;
        this.mode = mode;
        this.practiceArea = practiceArea;
        this.durationMinutes = durationMinutes;
        this.ratePerMinute = ratePerMinute;
        this.amount = amount;
        this.status = status;
    }

    public String getBookingId() { return bookingId; }
    public void setBookingId(String bookingId) { this.bookingId = bookingId; }
    public String getReference() { return reference; }
    public void setReference(String reference) { this.reference = reference; }
    public Long getDate() { return date; }
    public void setDate(Long date) { this.date = date; }
    public String getClientName() { return clientName; }
    public void setClientName(String clientName) { this.clientName = clientName; }
    public String getMode() { return mode; }
    public void setMode(String mode) { this.mode = mode; }
    public String getPracticeArea() { return practiceArea; }
    public void setPracticeArea(String practiceArea) { this.practiceArea = practiceArea; }
    public Integer getDurationMinutes() { return durationMinutes; }
    public void setDurationMinutes(Integer durationMinutes) { this.durationMinutes = durationMinutes; }
    public Double getRatePerMinute() { return ratePerMinute; }
    public void setRatePerMinute(Double ratePerMinute) { this.ratePerMinute = ratePerMinute; }
    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
}
