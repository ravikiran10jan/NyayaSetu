package com.nyayasetu.dto;

/** Advocate-submitted withdrawal request; the amount is validated server-side. */
public class WithdrawalRequest {
    private Double amount;
    private String note;

    public WithdrawalRequest() {}

    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
    public String getNote() { return note; }
    public void setNote(String note) { this.note = note; }
}
