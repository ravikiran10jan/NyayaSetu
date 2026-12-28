package com.nyayasetu.dto;

/**
 * Review item 1055: what the admin console sees when it asks the backend who it
 * is talking to. The point is the claim, not the account: {@code admin: true}
 * here means this very ID token carried the custom claim, which is the same
 * condition FirebaseTokenFilter turns into ROLE_ADMIN.
 */
public class WhoAmIResponse {

    private String uid;
    private String email;
    private boolean admin;
    private String role;

    public WhoAmIResponse() {}

    public WhoAmIResponse(String uid, String email, boolean admin, String role) {
        this.uid = uid;
        this.email = email;
        this.admin = admin;
        this.role = role;
    }

    public String getUid() { return uid; }
    public void setUid(String uid) { this.uid = uid; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public boolean isAdmin() { return admin; }
    public void setAdmin(boolean admin) { this.admin = admin; }
    public String getRole() { return role; }
    public void setRole(String role) { this.role = role; }
}
