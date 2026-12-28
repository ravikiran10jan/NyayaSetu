package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.DocumentReference;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.SetOptions;
import com.nyayasetu.model.PhoneIndex;
import org.springframework.stereotype.Repository;

import java.util.Map;
import java.util.concurrent.ExecutionException;

/**
 * The global mobile-number register (defect 1044).
 *
 * Firestore rules cannot police uniqueness here: {@code users} documents are
 * owner-read only, so a client can never see whether another account already
 * holds a number. This repository runs on the Admin SDK, which bypasses the
 * rules, and takes the claim in a transaction so the index row and the profile
 * field move together.
 */
@Repository
public class PhoneIndexRepository {

    /** What a claim attempt did to the register. */
    public enum ClaimOutcome { CLAIMED, ALREADY_OWNED, TAKEN }

    private final Firestore firestore;
    private static final String COLLECTION = "phoneIndex";
    private static final String USERS = "users";

    public PhoneIndexRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    /** Plain read for the lookup endpoint; never writes and never throws for a miss. */
    public PhoneIndex find(String number) throws ExecutionException, InterruptedException {
        if (number == null || number.isEmpty()) {
            return null;
        }
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(number).get().get();
        if (!snapshot.exists()) {
            return null;
        }
        return new PhoneIndex(snapshot.getId(), snapshot.getData());
    }

    /**
     * Claims {@code number} for {@code uid}.
     *
     * Read-then-write in one transaction: a free number is indexed and patched
     * onto the profile with a merge, so name/email/role are never wiped by a
     * plain set. A number already owned by the caller is a no-op success; one
     * owned by anybody else is reported as TAKEN and nothing is written.
     */
    public ClaimOutcome claim(String number, String uid, String email)
            throws ExecutionException, InterruptedException {
        DocumentReference indexRef = firestore.collection(COLLECTION).document(number);
        DocumentReference userRef = firestore.collection(USERS).document(uid);

        return firestore.runTransaction(transaction -> {
            DocumentSnapshot index = await(transaction.get(indexRef));
            if (index.exists()) {
                String holder = index.getString("uid");
                if (holder != null && holder.equals(uid)) {
                    return ClaimOutcome.ALREADY_OWNED;
                }
                if (holder != null && !holder.isEmpty()) {
                    return ClaimOutcome.TAKEN;
                }
                // A row with no owner cannot be honoured, so fall through and
                // let the caller's claim repair it.
            }

            long now = System.currentTimeMillis();
            PhoneIndex row = new PhoneIndex();
            row.setNumber(number);
            row.setUid(uid);
            row.setEmail(email != null ? email : "");
            row.setClaimedAt(now);
            transaction.set(indexRef, row.toMap());

            Map<String, Object> patch = Map.ofEntries(
                Map.entry("phone", number),
                Map.entry("phoneClaimedAt", now)
            );
            transaction.set(userRef, patch, SetOptions.merge());
            return ClaimOutcome.CLAIMED;
        }).get();
    }

    /**
     * A transaction callback cannot throw checked exceptions, so the underlying
     * future is unwrapped here and reported as an unchecked failure.
     */
    private static <T> T await(ApiFuture<T> future) {
        try {
            return future.get();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("Mobile number claim was interrupted", e);
        } catch (ExecutionException e) {
            throw new IllegalStateException("Mobile number claim could not read the register", e);
        }
    }
}
