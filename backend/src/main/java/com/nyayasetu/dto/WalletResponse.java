package com.nyayasetu.dto;

import java.util.List;

/** Advocate wallet: derived balances plus the revenue lines behind them. */
public class WalletResponse {
    private String lawyerId;
    private String advocateName;
    private String currency;
    private Double totalEarned;
    private Double pendingAmount;
    private Double availableBalance;
    private Double paidOutTotal;
    private Integer completedConsultations;
    private Integer totalBillableMinutes;
    private List<WalletTransactionResponse> transactions;

    public WalletResponse() {}

    public WalletResponse(String lawyerId, String advocateName, String currency,
                          Double totalEarned, Double pendingAmount, Double availableBalance,
                          Double paidOutTotal, Integer completedConsultations,
                          Integer totalBillableMinutes, List<WalletTransactionResponse> transactions) {
        this.lawyerId = lawyerId;
        this.advocateName = advocateName;
        this.currency = currency;
        this.totalEarned = totalEarned;
        this.pendingAmount = pendingAmount;
        this.availableBalance = availableBalance;
        this.paidOutTotal = paidOutTotal;
        this.completedConsultations = completedConsultations;
        this.totalBillableMinutes = totalBillableMinutes;
        this.transactions = transactions;
    }

    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
    public Double getTotalEarned() { return totalEarned; }
    public void setTotalEarned(Double totalEarned) { this.totalEarned = totalEarned; }
    public Double getPendingAmount() { return pendingAmount; }
    public void setPendingAmount(Double pendingAmount) { this.pendingAmount = pendingAmount; }
    public Double getAvailableBalance() { return availableBalance; }
    public void setAvailableBalance(Double availableBalance) { this.availableBalance = availableBalance; }
    public Double getPaidOutTotal() { return paidOutTotal; }
    public void setPaidOutTotal(Double paidOutTotal) { this.paidOutTotal = paidOutTotal; }
    public Integer getCompletedConsultations() { return completedConsultations; }
    public void setCompletedConsultations(Integer completedConsultations) { this.completedConsultations = completedConsultations; }
    public Integer getTotalBillableMinutes() { return totalBillableMinutes; }
    public void setTotalBillableMinutes(Integer totalBillableMinutes) { this.totalBillableMinutes = totalBillableMinutes; }
    public List<WalletTransactionResponse> getTransactions() { return transactions; }
    public void setTransactions(List<WalletTransactionResponse> transactions) { this.transactions = transactions; }
}
