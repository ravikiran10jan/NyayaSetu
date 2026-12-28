package com.nyayasetu.dto;

/**
 * Result of a successful claim. The number is echoed in full only to the
 * account that now holds it, alongside a masked form for UI that should not
 * show it in clear.
 */
public class PhoneClaimResponse {
    private String phone;
    private String maskedPhone;
    private Long claimedAt;

    public PhoneClaimResponse() {}

    public PhoneClaimResponse(String phone, String maskedPhone, Long claimedAt) {
        this.phone = phone;
        this.maskedPhone = maskedPhone;
        this.claimedAt = claimedAt;
    }

    public String getPhone() { return phone; }
    public void setPhone(String phone) { this.phone = phone; }
    public String getMaskedPhone() { return maskedPhone; }
    public void setMaskedPhone(String maskedPhone) { this.maskedPhone = maskedPhone; }
    public Long getClaimedAt() { return claimedAt; }
    public void setClaimedAt(Long claimedAt) { this.claimedAt = claimedAt; }
}
