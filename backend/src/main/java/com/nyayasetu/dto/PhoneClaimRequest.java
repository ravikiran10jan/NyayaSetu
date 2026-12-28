package com.nyayasetu.dto;

/** Body of POST /api/users/claim-phone: whatever the client typed. */
public class PhoneClaimRequest {
    private String phone;

    public PhoneClaimRequest() {}

    public String getPhone() { return phone; }
    public void setPhone(String phone) { this.phone = phone; }
}
