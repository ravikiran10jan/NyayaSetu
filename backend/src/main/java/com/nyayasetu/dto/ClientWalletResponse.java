package com.nyayasetu.dto;

import java.util.List;

/**
 * A client's consultation charges and what has been recorded as paid.
 *
 * Review item 1052: the advocate side had earnings and withdrawals while a client
 * had nothing. No payment gateway is integrated, so inAppPaymentsEnabled is
 * always false and the payment notice says so in words rather than implying the
 * app can take a card.
 */
public class ClientWalletResponse {
    private boolean inAppPaymentsEnabled;
    private String currency;
    private List<ClientChargeView> consultations;
    private double totalCharges;
    private double totalPaid;
    private double outstanding;
    private String paymentNotice;

    public ClientWalletResponse() {}

    public ClientWalletResponse(boolean inAppPaymentsEnabled, String currency, List<ClientChargeView> consultations,
                                double totalCharges, double totalPaid, double outstanding, String paymentNotice) {
        this.inAppPaymentsEnabled = inAppPaymentsEnabled;
        this.currency = currency;
        this.consultations = consultations;
        this.totalCharges = totalCharges;
        this.totalPaid = totalPaid;
        this.outstanding = outstanding;
        this.paymentNotice = paymentNotice;
    }

    public boolean isInAppPaymentsEnabled() { return inAppPaymentsEnabled; }
    public void setInAppPaymentsEnabled(boolean inAppPaymentsEnabled) { this.inAppPaymentsEnabled = inAppPaymentsEnabled; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
    public List<ClientChargeView> getConsultations() { return consultations; }
    public void setConsultations(List<ClientChargeView> consultations) { this.consultations = consultations; }
    public double getTotalCharges() { return totalCharges; }
    public void setTotalCharges(double totalCharges) { this.totalCharges = totalCharges; }
    public double getTotalPaid() { return totalPaid; }
    public void setTotalPaid(double totalPaid) { this.totalPaid = totalPaid; }
    public double getOutstanding() { return outstanding; }
    public void setOutstanding(double outstanding) { this.outstanding = outstanding; }
    public String getPaymentNotice() { return paymentNotice; }
    public void setPaymentNotice(String paymentNotice) { this.paymentNotice = paymentNotice; }
}
