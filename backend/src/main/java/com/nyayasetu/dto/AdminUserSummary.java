package com.nyayasetu.dto;

/**
 * One row of the operations console's account list (defect 1036).
 *
 * Only identifying fields are exposed. The profile document itself stays
 * private to its owner under Firestore rules, so this Admin-SDK read is the
 * only place an operator can see that a number appears on two accounts.
 */
public class AdminUserSummary {
    private String uid;
    private String name;
    private String email;
    private String phone;
    private String role;
    private Boolean isVerified;
    private String lawyerId;
    private Long createdAt;

    public AdminUserSummary() {}

    public String getUid() { return uid; }
    public void setUid(String uid) { this.uid = uid; }
    public String getName() { return name; }
    public void setName(String name) { this.name = name; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public String getPhone() { return phone; }
    public void setPhone(String phone) { this.phone = phone; }
    public String getRole() { return role; }
    public void setRole(String role) { this.role = role; }
    public Boolean getIsVerified() { return isVerified; }
    public void setIsVerified(Boolean isVerified) { this.isVerified = isVerified; }
    public String getLawyerId() { return lawyerId; }
    public void setLawyerId(String lawyerId) { this.lawyerId = lawyerId; }
    public Long getCreatedAt() { return createdAt; }
    public void setCreatedAt(Long createdAt) { this.createdAt = createdAt; }
}
