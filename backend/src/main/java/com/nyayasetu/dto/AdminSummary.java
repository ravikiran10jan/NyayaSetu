package com.nyayasetu.dto;

import java.util.Map;

/**
 * One small operational overview object (defect 1036).
 *
 * Every figure is counted in Java from whole-collection reads in
 * AdminOperationsService, so serving this needs no new Firestore index.
 * Earnings use the same arithmetic as the advocate wallet, so the two agree.
 */
public class AdminSummary {
    private int totalUsers;
    private int totalAdvocates;
    private Map<String, Integer> advocatesByStatus;
    private int totalBookings;
    private Map<String, Integer> bookingsByStatus;
    private int completedConsultations;
    private double totalEarningsAccrued;
    private String currency;
    private int pendingWithdrawals;
    private double pendingWithdrawalAmount;
    private int approvedWithdrawals;
    private double approvedWithdrawalAmount;
    private double totalWithdrawn;
    private long generatedAt;

    public AdminSummary() {}

    public int getTotalUsers() { return totalUsers; }
    public void setTotalUsers(int totalUsers) { this.totalUsers = totalUsers; }
    public int getTotalAdvocates() { return totalAdvocates; }
    public void setTotalAdvocates(int totalAdvocates) { this.totalAdvocates = totalAdvocates; }
    public Map<String, Integer> getAdvocatesByStatus() { return advocatesByStatus; }
    public void setAdvocatesByStatus(Map<String, Integer> advocatesByStatus) { this.advocatesByStatus = advocatesByStatus; }
    public int getTotalBookings() { return totalBookings; }
    public void setTotalBookings(int totalBookings) { this.totalBookings = totalBookings; }
    public Map<String, Integer> getBookingsByStatus() { return bookingsByStatus; }
    public void setBookingsByStatus(Map<String, Integer> bookingsByStatus) { this.bookingsByStatus = bookingsByStatus; }
    public int getCompletedConsultations() { return completedConsultations; }
    public void setCompletedConsultations(int completedConsultations) { this.completedConsultations = completedConsultations; }
    public double getTotalEarningsAccrued() { return totalEarningsAccrued; }
    public void setTotalEarningsAccrued(double totalEarningsAccrued) { this.totalEarningsAccrued = totalEarningsAccrued; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
    public int getPendingWithdrawals() { return pendingWithdrawals; }
    public void setPendingWithdrawals(int pendingWithdrawals) { this.pendingWithdrawals = pendingWithdrawals; }
    public double getPendingWithdrawalAmount() { return pendingWithdrawalAmount; }
    public void setPendingWithdrawalAmount(double pendingWithdrawalAmount) { this.pendingWithdrawalAmount = pendingWithdrawalAmount; }
    public int getApprovedWithdrawals() { return approvedWithdrawals; }
    public void setApprovedWithdrawals(int approvedWithdrawals) { this.approvedWithdrawals = approvedWithdrawals; }
    public double getApprovedWithdrawalAmount() { return approvedWithdrawalAmount; }
    public void setApprovedWithdrawalAmount(double approvedWithdrawalAmount) { this.approvedWithdrawalAmount = approvedWithdrawalAmount; }
    public double getTotalWithdrawn() { return totalWithdrawn; }
    public void setTotalWithdrawn(double totalWithdrawn) { this.totalWithdrawn = totalWithdrawn; }
    public long getGeneratedAt() { return generatedAt; }
    public void setGeneratedAt(long generatedAt) { this.generatedAt = generatedAt; }
}
