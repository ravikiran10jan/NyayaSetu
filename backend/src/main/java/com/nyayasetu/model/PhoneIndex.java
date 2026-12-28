package com.nyayasetu.model;

import java.util.Map;

/**
 * One row of the global mobile-number register (defect 1044).
 *
 * The document id IS the normalised E.164 number, so Firestore's own document
 * identity is what makes a number unique. The number is therefore not repeated
 * inside the document body.
 */
public class PhoneIndex {
    private String number;
    private String uid;
    private String email;
    private Long claimedAt;

    public PhoneIndex() {}

    public PhoneIndex(String number, Map<String, Object> map) {
        this.number = number;
        this.uid = (String) map.get("uid");
        this.email = (String) map.get("email");
        Object claimed = map.get("claimedAt");
        this.claimedAt = claimed instanceof Number ? ((Number) claimed).longValue() : null;
    }

    public Map<String, Object> toMap() {
        // Map.entry rejects nulls, so every field is defaulted inline.
        return Map.ofEntries(
            Map.entry("uid", uid != null ? uid : ""),
            Map.entry("email", email != null ? email : ""),
            Map.entry("claimedAt", claimedAt != null ? claimedAt : 0L)
        );
    }

    public String getNumber() { return number; }
    public void setNumber(String number) { this.number = number; }
    public String getUid() { return uid; }
    public void setUid(String uid) { this.uid = uid; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public Long getClaimedAt() { return claimedAt; }
    public void setClaimedAt(Long claimedAt) { this.claimedAt = claimedAt; }
}
