package com.nyayasetu.repository;

import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import org.springframework.stereotype.Repository;

import java.util.concurrent.ExecutionException;

/**
 * Read-only lookup of a client's display name for advocate-facing revenue
 * entries. The profile document is private to its owner under Firestore rules,
 * so the Admin SDK path here is the only place the name can be resolved.
 */
@Repository
public class ClientProfileRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "users";

    public ClientProfileRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    /** Display name for a client account, or null when it is not available. */
    public String findDisplayName(String userId) throws ExecutionException, InterruptedException {
        if (userId == null || userId.isBlank()) {
            return null;
        }
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(userId).get().get();
        if (!snapshot.exists()) {
            return null;
        }
        String name = snapshot.getString("name");
        if (name == null || name.isBlank()) {
            name = snapshot.getString("displayName");
        }
        return name == null || name.isBlank() ? null : name.trim();
    }
}
