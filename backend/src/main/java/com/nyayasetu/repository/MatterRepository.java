package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.*;
import com.nyayasetu.model.LegalMatter;
import org.springframework.stereotype.Repository;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutionException;

@Repository
public class MatterRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "legalMatters";

    public MatterRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    public LegalMatter save(LegalMatter matter) throws ExecutionException, InterruptedException {
        if (matter.getId() == null || matter.getId().isEmpty()) {
            DocumentReference docRef = firestore.collection(COLLECTION).document();
            matter.setId(docRef.getId());
            ApiFuture<WriteResult> future = docRef.set(matter.toMap());
            future.get();
        } else {
            ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                    .document(matter.getId())
                    .set(matter.toMap());
            future.get();
        }
        return matter;
    }

    public LegalMatter findById(String id) throws ExecutionException, InterruptedException {
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(id).get().get();
        if (snapshot.exists()) {
            return new LegalMatter(snapshot.getData());
        }
        return null;
    }

    /**
     * Creates {@code matter} at most once for its (ownerUserId, idempotencyKey)
     * pair.
     *
     * The document id is derived deterministically from that pair and the write
     * runs inside a Firestore transaction: two concurrent requests for the same
     * key serialise on the document, so the loser observes the winner's row and
     * returns it with {@code created=false} instead of writing a duplicate.
     * This is the Firestore equivalent of a unique index plus a conflict
     * fallback.
     */
    public SaveOutcome createIfAbsent(LegalMatter matter)
            throws ExecutionException, InterruptedException {

        String documentId = idempotencyDocumentId(matter.getOwnerUserId(), matter.getIdempotencyKey());
        matter.setId(documentId);
        DocumentReference docRef = firestore.collection(COLLECTION).document(documentId);

        ApiFuture<SaveOutcome> future = firestore.runTransaction(transaction -> {
            DocumentSnapshot snapshot = transaction.get(docRef).get();
            if (snapshot.exists()) {
                // Concurrent (or earlier) create for the same submission: the
                // stored row wins and no second document is written.
                return new SaveOutcome(new LegalMatter(snapshot.getData()), false);
            }
            transaction.set(docRef, matter.toMap());
            return new SaveOutcome(matter, true);
        });
        return future.get();
    }

    /**
     * Deterministic Firestore id for one idempotent submission. Hashing keeps
     * the id short and free of '/', and folding the owner into the seed scopes
     * the key to the authenticated user.
     */
    static String idempotencyDocumentId(String ownerUserId, String idempotencyKey) {
        String seed = (ownerUserId != null ? ownerUserId : "")
                + ":" + (idempotencyKey != null ? idempotencyKey : "");
        return "idem-" + sha256Hex(seed);
    }

    private static String sha256Hex(String value) {
        final char[] hexDigits = "0123456789abcdef".toCharArray();
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder(digest.length * 2);
            for (byte b : digest) {
                hex.append(hexDigits[(b >> 4) & 0x0f]).append(hexDigits[b & 0x0f]);
            }
            return hex.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 is not available", e);
        }
    }

    /** Outcome of {@link #createIfAbsent}; {@code created} is false on replay. */
    public record SaveOutcome(LegalMatter matter, boolean created) {}

    public List<LegalMatter> findByOwnerUserId(String ownerUserId) throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("ownerUserId", ownerUserId)
                .orderBy("createdAt", Query.Direction.DESCENDING)
                .get();
        List<LegalMatter> matters = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            matters.add(new LegalMatter(document.getData()));
        }
        return matters;
    }

    public List<LegalMatter> findByLawyerId(String lawyerId) throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("lawyerId", lawyerId)
                .orderBy("createdAt", Query.Direction.DESCENDING)
                .get();
        List<LegalMatter> matters = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            matters.add(new LegalMatter(document.getData()));
        }
        return matters;
    }

    public LegalMatter update(LegalMatter matter) throws ExecutionException, InterruptedException {
        ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                .document(matter.getId())
                .set(matter.toMap());
        future.get();
        return matter;
    }

    public void delete(String id) throws ExecutionException, InterruptedException {
        ApiFuture<WriteResult> future = firestore.collection(COLLECTION).document(id).delete();
        future.get();
    }
}
