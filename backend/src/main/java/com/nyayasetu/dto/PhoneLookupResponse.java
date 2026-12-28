package com.nyayasetu.dto;

/**
 * Answer to GET /api/users/phones/{e164}.
 *
 * Deliberately two booleans and a masked number: which other account holds a
 * number is never revealed, so the endpoint cannot be used to enumerate users.
 *
 * mine  - the caller's own account holds this number.
 * taken - somebody holds it (mine is then also true when it is the caller).
 */
public class PhoneLookupResponse {
    private boolean mine;
    private boolean taken;
    private String maskedPhone;

    public PhoneLookupResponse() {}

    public PhoneLookupResponse(boolean mine, boolean taken, String maskedPhone) {
        this.mine = mine;
        this.taken = taken;
        this.maskedPhone = maskedPhone;
    }

    public boolean isMine() { return mine; }
    public void setMine(boolean mine) { this.mine = mine; }
    public boolean isTaken() { return taken; }
    public void setTaken(boolean taken) { this.taken = taken; }
    public String getMaskedPhone() { return maskedPhone; }
    public void setMaskedPhone(String maskedPhone) { this.maskedPhone = maskedPhone; }
}
