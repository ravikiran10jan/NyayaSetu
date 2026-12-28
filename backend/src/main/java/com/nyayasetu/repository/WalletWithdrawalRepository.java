package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.DocumentReference;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.QuerySnapshot;
import com.google.cloud.firestore.WriteResult;
import com.nyayasetu.model.WalletWithdrawal;
import org.springframework.stereotype.Repository;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.ExecutionException;

@Repository
public class WalletWithdrawalRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "walletWithdrawals";

    public WalletWithdrawalRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    public WalletWithdrawal save(WalletWithdrawal withdrawal) throws ExecutionException, InterruptedException {
        if (withdrawal.getId() == null || withdrawal.getId().isEmpty()) {
            DocumentReference docRef = firestore.collection(COLLECTION).document();
            withdrawal.setId(docRef.getId());
            ApiFuture<WriteResult> future = docRef.set(withdrawal.toMap());
            future.get();
        } else {
            ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                    .document(withdrawal.getId())
                    .set(withdrawal.toMap());
            future.get();
        }
        return withdrawal;
    }

    public WalletWithdrawal findById(String id) throws ExecutionException, InterruptedException {
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(id).get().get();
        if (!snapshot.exists()) {
            return null;
        }
        WalletWithdrawal withdrawal = new WalletWithdrawal(snapshot.getData());
        withdrawal.setId(snapshot.getId());
        return withdrawal;
    }

    /**
     * Single-field filter sorted in memory, so this never needs a new composite
     * Firestore index to be deployed before the endpoint can serve requests.
     */
    public List<WalletWithdrawal> findByLawyerId(String lawyerId) throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("lawyerId", lawyerId)
                .get();
        List<WalletWithdrawal> withdrawals = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            WalletWithdrawal withdrawal = new WalletWithdrawal(document.getData());
            withdrawal.setId(document.getId());
            withdrawals.add(withdrawal);
        }
        withdrawals.sort(Comparator.comparing(
                (WalletWithdrawal w) -> w.getRequestedAt() != null ? w.getRequestedAt() : 0L).reversed());
        return withdrawals;
    }

    public WalletWithdrawal update(WalletWithdrawal withdrawal) throws ExecutionException, InterruptedException {
        ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                .document(withdrawal.getId())
                .set(withdrawal.toMap());
        future.get();
        return withdrawal;
    }
}
