package com.nyayasetu.dto;

import com.nyayasetu.model.Lawyer;

/**
 * Result of an admin review action. Carries the updated application plus
 * whether the applicant's Firebase account could be linked, so the reviewing
 * operator learns immediately when an approved advocate still needs to sign up.
 */
public class LawyerReviewResult {

    private Lawyer lawyer;
    private boolean accountLinked;
    private String accountMessage;

    public LawyerReviewResult() {}

    public LawyerReviewResult(Lawyer lawyer, boolean accountLinked, String accountMessage) {
        this.lawyer = lawyer;
        this.accountLinked = accountLinked;
        this.accountMessage = accountMessage;
    }

    public Lawyer getLawyer() { return lawyer; }
    public void setLawyer(Lawyer lawyer) { this.lawyer = lawyer; }
    public boolean isAccountLinked() { return accountLinked; }
    public void setAccountLinked(boolean accountLinked) { this.accountLinked = accountLinked; }
    public String getAccountMessage() { return accountMessage; }
    public void setAccountMessage(String accountMessage) { this.accountMessage = accountMessage; }
}
