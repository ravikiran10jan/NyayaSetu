package com.nyayasetu.repository;

import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.SetOptions;
import org.springframework.stereotype.Repository;

import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutionException;

/**
 * Writes the client-side {@code users} profile document.
 *
 * The advocate role and verification badge are authoritative here: Firestore
 * rules keep both fields immutable for the owning user, so only the Admin SDK
 * path (this repository) can grant them, and only once an application has been
 * reviewed.
 */
@Repository
public class UserProfileRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "users";

    public UserProfileRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    public void grantAdvocateRole(String uid, String lawyerId) throws ExecutionException, InterruptedException {
        Map<String, Object> patch = new HashMap<>();
        patch.put("role", "advocate");
        patch.put("isVerified", true);
        patch.put("lawyerId", lawyerId);
        patch.put("verifiedAt", System.currentTimeMillis());
        firestore.collection(COLLECTION).document(uid).set(patch, SetOptions.merge()).get();
    }

    /**
     * The advocate record linked to this account, as written by
     * {@link #grantAdvocateRole} when an application is approved.
     *
     * This is the authoritative uid -> lawyer link. It is absent for advocates
     * who were approved before they registered (their users document was never
     * written), so callers must still fall back to matching on account email.
     *
     * @return the lawyer document id, or {@code null} when the account has none
     */
    public String findLawyerId(String uid) throws ExecutionException, InterruptedException {
        if (uid == null || uid.isBlank()) {
            return null;
        }
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(uid).get().get();
        if (!snapshot.exists()) {
            return null;
        }
        Object value = snapshot.get("lawyerId");
        if (!(value instanceof String)) {
            return null;
        }
        String lawyerId = ((String) value).trim();
        return lawyerId.isEmpty() ? null : lawyerId;
    }

    /**
     * Withdraws the verified badge and drops the account back to a client, since
     * advocate access is only meaningful for a published profile. The account and
     * the reviewer trail are kept so the decision stays auditable.
     */
    public void revokeVerification(String uid, String status) throws ExecutionException, InterruptedException {
        Map<String, Object> patch = new HashMap<>();
        patch.put("role", "client");
        patch.put("isVerified", false);
        patch.put("verificationStatus", status);
        patch.put("verifiedAt", 0L);
        patch.put("lawyerId", null);
        firestore.collection(COLLECTION).document(uid).set(patch, SetOptions.merge()).get();
    }
}
