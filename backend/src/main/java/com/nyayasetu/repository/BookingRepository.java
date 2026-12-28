package com.nyayasetu.repository;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.*;
import com.nyayasetu.model.AdvocateBooking;
import org.springframework.stereotype.Repository;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutionException;

@Repository
public class BookingRepository {

    private final Firestore firestore;
    private static final String COLLECTION = "advocateBookings";

    public BookingRepository(Firestore firestore) {
        this.firestore = firestore;
    }

    public AdvocateBooking save(AdvocateBooking booking) throws ExecutionException, InterruptedException {
        if (booking.getId() == null || booking.getId().isEmpty()) {
            DocumentReference docRef = firestore.collection(COLLECTION).document();
            booking.setId(docRef.getId());
            ApiFuture<WriteResult> future = docRef.set(booking.toMap());
            future.get();
        } else {
            ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                    .document(booking.getId())
                    .set(booking.toMap());
            future.get();
        }
        return booking;
    }

    public AdvocateBooking findById(String id) throws ExecutionException, InterruptedException {
        DocumentSnapshot snapshot = firestore.collection(COLLECTION).document(id).get().get();
        if (snapshot.exists()) {
            return new AdvocateBooking(snapshot.getData());
        }
        return null;
    }

    public List<AdvocateBooking> findByClientUserId(String clientUserId) throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("clientUserId", clientUserId)
                .orderBy("scheduledStartsAt", Query.Direction.DESCENDING)
                .get();
        List<AdvocateBooking> bookings = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            bookings.add(new AdvocateBooking(document.getData()));
        }
        return bookings;
    }

    public List<AdvocateBooking> findByLawyerId(String lawyerId) throws ExecutionException, InterruptedException {
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("lawyerId", lawyerId)
                .orderBy("scheduledStartsAt", Query.Direction.DESCENDING)
                .get();
        List<AdvocateBooking> bookings = new ArrayList<>();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            bookings.add(new AdvocateBooking(document.getData()));
        }
        return bookings;
    }

    public List<AdvocateBooking> findConflictingBookings(String lawyerId, Long scheduledStartsAt, Long scheduledEndsAt) 
            throws ExecutionException, InterruptedException {
        return findConflictingBookings(lawyerId, scheduledStartsAt, scheduledEndsAt, null);
    }

    /**
     * The same overlap test, ignoring one booking by id.
     *
     * Rescheduling needs this: the booking being moved is still requested or
     * accepted while it is being edited, so without the exclusion it would
     * collide with its own previous slot. Still one equality filter (automatic
     * index) plus an in-memory test, so no composite index is required.
     */
    public List<AdvocateBooking> findConflictingBookings(String lawyerId, Long scheduledStartsAt,
                                                         Long scheduledEndsAt, String excludeBookingId)
            throws ExecutionException, InterruptedException {
        List<AdvocateBooking> bookings = new ArrayList<>();
        if (lawyerId == null || lawyerId.trim().isEmpty()
                || scheduledStartsAt == null || scheduledEndsAt == null) {
            return bookings;
        }
        // Single-field filter (uses the automatic index) + in-memory overlap test,
        // so this never depends on a multi-field composite index being deployed.
        ApiFuture<QuerySnapshot> future = firestore.collection(COLLECTION)
                .whereEqualTo("lawyerId", lawyerId)
                .get();
        for (DocumentSnapshot document : future.get().getDocuments()) {
            AdvocateBooking b = new AdvocateBooking(document.getData());
            if (excludeBookingId != null
                    && (excludeBookingId.equals(document.getId()) || excludeBookingId.equals(b.getId()))) {
                continue;
            }
            boolean active = "requested".equals(b.getStatus()) || "accepted".equals(b.getStatus());
            if (!active || b.getScheduledStartsAt() == null || b.getScheduledEndsAt() == null) {
                continue;
            }
            if (b.getScheduledStartsAt() <= scheduledEndsAt && b.getScheduledEndsAt() >= scheduledStartsAt) {
                bookings.add(b);
            }
        }
        return bookings;
    }

    public AdvocateBooking update(AdvocateBooking booking) throws ExecutionException, InterruptedException {
        ApiFuture<WriteResult> future = firestore.collection(COLLECTION)
                .document(booking.getId())
                .set(booking.toMap());
        future.get();
        return booking;
    }

    public void delete(String id) throws ExecutionException, InterruptedException {
        ApiFuture<WriteResult> future = firestore.collection(COLLECTION).document(id).delete();
        future.get();
    }
}
