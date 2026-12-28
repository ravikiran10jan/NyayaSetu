package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.DocumentReference;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.QuerySnapshot;
import com.google.cloud.firestore.WriteResult;
import com.nyayasetu.model.ClientPayment;
import org.springframework.stereotype.Repository;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutionException;

/**
 * Client payment records (Review item 1052).
 *
 * Every lookup is a single-field equality query, which uses the automatic
 * Firestore index: a whereEqualTo plus orderBy pair would need a composite index
 * that is not declared and would fail with FAILED_PRECONDITION in production.
 */
@Repository
public class ClientPaymentRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "clientPayments";

    public ClientPaymentRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    public ClientPayment save(ClientPayment payment) throws ExecutionException, InterruptedException {
        if (payment.getId() == null || payment.getId().isEmpty()) {
            DocumentReference docRef = firestore.collection(COLLECTION).document();
            payment.setId(docRef.getId());
            ApiFuture<WriteResult> future = docRef.set(payment.toMap());
            future.get();
        } else {
            ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                    .document(payment.getId())
                    .set(payment.toMap());
            future.get();
        }
        return payment;
    }

    /** The record for one consultation, or null when nothing was recorded. */
    public ClientPayment findByBookingId(String bookingId) throws ExecutionException, InterruptedException {
        if (bookingId == null || bookingId.isBlank()) {
            return null;
        }
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("bookingId", bookingId)
                .get();
        for (com.google.cloud.firestore.DocumentSnapshot document : future.get().getDocuments()) {
            return toModel(document);
        }
        return null;
    }

    public List<ClientPayment> findByClientUserId(String clientUserId) throws ExecutionException, InterruptedException {
        List<ClientPayment> payments = new ArrayList<>();
        if (clientUserId == null || clientUserId.isBlank()) {
            return payments;
        }
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("clientUserId", clientUserId)
                .get();
        for (com.google.cloud.firestore.DocumentSnapshot document : future.get().getDocuments()) {
            payments.add(toModel(document));
        }
        return payments;
    }

    private ClientPayment toModel(com.google.cloud.firestore.DocumentSnapshot document) {
        ClientPayment payment = new ClientPayment(document.getData());
        payment.setId(document.getId());
        return payment;
    }
}
