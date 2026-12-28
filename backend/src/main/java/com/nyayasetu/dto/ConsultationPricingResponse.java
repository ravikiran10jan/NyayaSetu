package com.nyayasetu.dto;

/**
 * What one consultation with an advocate costs this caller, decided by the
 * server.
 *
 * Review item 1048: an advocate who advertises paid charges and then enables a
 * free first consultation still showed the paid figures, because the app decided
 * eligibility from its own possibly stale copy of the advocate list. The app now
 * renders these numbers instead, so the answer is the same in discovery, at
 * booking time and on the bill.
 *
 * The advertised rates are reported alongside the effective ones: the profile
 * keeps its list price, and only the caller's eligible first consultation is
 * charged at zero.
 */
public class ConsultationPricingResponse {
    private String advocateId;
    private String advocateName;
    private double chatRatePerMinute;
    private double callRatePerMinute;
    private boolean hasRates;
    private boolean freeFirstConsultation;
    private boolean freeFirstEligible;
    private String freeFirstReason;
    private double effectiveChatRatePerMinute;
    private double effectiveCallRatePerMinute;
    private String currency;

    public ConsultationPricingResponse() {}

    public ConsultationPricingResponse(String advocateId, String advocateName,
                                       double chatRatePerMinute, double callRatePerMinute,
                                       boolean hasRates, boolean freeFirstConsultation,
                                       boolean freeFirstEligible, String freeFirstReason,
                                       double effectiveChatRatePerMinute, double effectiveCallRatePerMinute,
                                       String currency) {
        this.advocateId = advocateId;
        this.advocateName = advocateName;
        this.chatRatePerMinute = chatRatePerMinute;
        this.callRatePerMinute = callRatePerMinute;
        this.hasRates = hasRates;
        this.freeFirstConsultation = freeFirstConsultation;
        this.freeFirstEligible = freeFirstEligible;
        this.freeFirstReason = freeFirstReason;
        this.effectiveChatRatePerMinute = effectiveChatRatePerMinute;
        this.effectiveCallRatePerMinute = effectiveCallRatePerMinute;
        this.currency = currency;
    }

    public String getAdvocateId() { return advocateId; }
    public void setAdvocateId(String advocateId) { this.advocateId = advocateId; }
    public String getAdvocateName() { return advocateName; }
    public void setAdvocateName(String advocateName) { this.advocateName = advocateName; }
    public double getChatRatePerMinute() { return chatRatePerMinute; }
    public void setChatRatePerMinute(double chatRatePerMinute) { this.chatRatePerMinute = chatRatePerMinute; }
    public double getCallRatePerMinute() { return callRatePerMinute; }
    public void setCallRatePerMinute(double callRatePerMinute) { this.callRatePerMinute = callRatePerMinute; }
    public boolean isHasRates() { return hasRates; }
    public void setHasRates(boolean hasRates) { this.hasRates = hasRates; }
    public boolean isFreeFirstConsultation() { return freeFirstConsultation; }
    public void setFreeFirstConsultation(boolean freeFirstConsultation) { this.freeFirstConsultation = freeFirstConsultation; }
    public boolean isFreeFirstEligible() { return freeFirstEligible; }
    public void setFreeFirstEligible(boolean freeFirstEligible) { this.freeFirstEligible = freeFirstEligible; }
    public String getFreeFirstReason() { return freeFirstReason; }
    public void setFreeFirstReason(String freeFirstReason) { this.freeFirstReason = freeFirstReason; }
    public double getEffectiveChatRatePerMinute() { return effectiveChatRatePerMinute; }
    public void setEffectiveChatRatePerMinute(double effectiveChatRatePerMinute) { this.effectiveChatRatePerMinute = effectiveChatRatePerMinute; }
    public double getEffectiveCallRatePerMinute() { return effectiveCallRatePerMinute; }
    public void setEffectiveCallRatePerMinute(double effectiveCallRatePerMinute) { this.effectiveCallRatePerMinute = effectiveCallRatePerMinute; }
    public String getCurrency() { return currency; }
    public void setCurrency(String currency) { this.currency = currency; }
}
