package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.Timestamp;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.QuerySnapshot;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.WalletWithdrawal;
import org.springframework.stereotype.Repository;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutionException;

/**
 * Whole-collection reads for the operations console (defect 1036).
 *
 * Every per-owner repository filters by an id, which cannot answer "show me
 * everything". These methods therefore read a collection once and leave all
 * filtering and sorting to Java: a whereEqualTo plus orderBy pair would need a
 * composite index to be deployed before the console could serve a single
 * request, and this project has been burned by that before.
 */
@Repository
public class AdminOperationsRepository {

    private static final String USERS = "users";
    private static final String BOOKINGS = "advocateBookings";
    private static final String WITHDRAWALS = "walletWithdrawals";

    private final Firestore firestore;

    public AdminOperationsRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    /**
     * Raw {@code users} documents with the document id added under "id".
     *
     * Profile documents are written by the Flutter client and vary by role, so
     * they are returned as maps rather than forced through a model: a missing
     * or oddly typed field must not fail the whole listing. "createdAt" falls
     * back to the document's own create time when the client never stored one.
     */
    public List<Map<String, Object>> findAllUsers() throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(USERS).get();
        List<Map<String, Object>> users = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            Map<String, Object> data = document.getData() != null
                    ? new HashMap<>(document.getData())
                    : new HashMap<>();
            data.put("id", document.getId());
            if (!(data.get("createdAt") instanceof Number)) {
                Timestamp created = document.getCreateTime();
                if (created != null) {
                    data.put("createdAt", created.toDate().getTime());
                }
            }
            users.add(data);
        }
        return users;
    }

    /** Every consultation on the platform; the caller sorts and filters. */
    public List<AdvocateBooking> findAllBookings() throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(BOOKINGS).get();
        List<AdvocateBooking> bookings = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            Map<String, Object> data = document.getData();
            if (data == null) {
                continue;
            }
            AdvocateBooking booking = new AdvocateBooking(data);
            booking.setId(document.getId());
            bookings.add(booking);
        }
        return bookings;
    }

    /** Every withdrawal request, across all advocates; the caller sorts. */
    public List<WalletWithdrawal> findAllWithdrawals() throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(WITHDRAWALS).get();
        List<WalletWithdrawal> withdrawals = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            Map<String, Object> data = document.getData();
            if (data == null) {
                continue;
            }
            WalletWithdrawal withdrawal = new WalletWithdrawal(data);
            withdrawal.setId(document.getId());
            withdrawals.add(withdrawal);
        }
        return withdrawals;
    }
}
