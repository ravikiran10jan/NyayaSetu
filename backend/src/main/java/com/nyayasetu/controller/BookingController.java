package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.BookingRequest;
import com.nyayasetu.dto.BookingResponse;
import com.nyayasetu.dto.ConsultationPricingResponse;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.service.BookingService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutionException;
import java.util.stream.Collectors;

/**
 * Consultation endpoints.
 *
 * The caller is never re-identified here: every advocate check hands the
 * principal to {@link BookingService#resolveCallerLawyer(FirebaseUserPrincipal)},
 * which maps uid -> users/{uid}.lawyerId (falling back to an email match) to a
 * stored advocate profile. Comparing a uid or an email to a lawyer id is what
 * made Accept and Mark complete fail for every caller.
 */
@RestController
@RequestMapping("/api")
public class BookingController {

    private final BookingService bookingService;

    public BookingController(BookingService bookingService) {
        this.bookingService = bookingService;
    }

    @PostMapping("/bookings")
    public ResponseEntity<ApiResponse<BookingResponse>> createBooking(
            @RequestBody BookingRequest request,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {
        
        try {
            AdvocateBooking booking = bookingService.createBooking(
                request, principal.getEmail(), principal.getUid());
            return ResponseEntity.status(201).body(
                ApiResponse.success("Booking created successfully", new BookingResponse(booking)));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(409).body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Review item 1048: what one consultation with this advocate costs the signed
     * in client, decided by the server. The app renders these figures instead of
     * deciding eligibility from its cached advocate list, so enabling a free first
     * consultation shows Rs 0 immediately while the paid rates stay for later
     * sessions.
     */
    @GetMapping("/bookings/pricing/{advocateId}")
    public ResponseEntity<ApiResponse<ConsultationPricingResponse>> getConsultationPricing(
            @PathVariable String advocateId,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        ConsultationPricingResponse pricing = bookingService.getConsultationPricing(advocateId, principal);
        if (pricing == null) {
            return ResponseEntity.status(404).body(ApiResponse.error("Advocate not found"));
        }
        return ResponseEntity.ok(ApiResponse.success(pricing));
    }

    @GetMapping("/bookings/my")
    public ResponseEntity<ApiResponse<List<BookingResponse>>> getMyBookings(
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {
        
        List<AdvocateBooking> bookings = bookingService.getClientBookings(principal.getUid());
        List<BookingResponse> responses = bookings.stream()
            .map(BookingResponse::new)
            .collect(Collectors.toList());
        
        return ResponseEntity.ok(ApiResponse.success(responses));
    }

    /**
     * One consultation. The client who booked it and the assigned advocate may
     * read it; anyone else gets 403 and an unknown id gets 404.
     */
    @GetMapping("/bookings/{id}")
    public ResponseEntity<ApiResponse<BookingResponse>> getBooking(
            @PathVariable String id,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        try {
            AdvocateBooking booking = bookingService.getBookingForCaller(id, principal);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(ApiResponse.success(new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Cancels a consultation; the record is retained with its reason. The body is
     * optional: {"reason": "..."}.
     */
    @PutMapping("/bookings/{id}/cancel")
    public ResponseEntity<ApiResponse<BookingResponse>> cancelBooking(
            @PathVariable String id,
            @RequestBody(required = false) Map<String, Object> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        String reason = body == null ? null : asString(body.get("reason"));
        try {
            AdvocateBooking booking = bookingService.cancelBooking(id, principal, reason);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(
                ApiResponse.success("Consultation cancelled", new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException | IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Moves a consultation to a new slot. Body: {"scheduledStartsAt": <epoch
     * millis>, "scheduledEndsAt": <epoch millis>}. Same rules as booking, and the
     * advocate has to accept the new time.
     */
    @PutMapping("/bookings/{id}/reschedule")
    public ResponseEntity<ApiResponse<BookingResponse>> rescheduleBooking(
            @PathVariable String id,
            @RequestBody(required = false) Map<String, Object> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        Long scheduledStartsAt = body == null ? null : asLong(body.get("scheduledStartsAt"));
        Long scheduledEndsAt = body == null ? null : asLong(body.get("scheduledEndsAt"));
        try {
            AdvocateBooking booking = bookingService.rescheduleBooking(
                id, principal, scheduledStartsAt, scheduledEndsAt);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(ApiResponse.success(
                "Consultation rescheduled and awaiting advocate acceptance",
                new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException | IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    @GetMapping("/advocate/bookings")
    public ResponseEntity<ApiResponse<List<BookingResponse>>> getLawyerBookings(
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {
        
        // Same resolver accept and complete use, so the list and the actions agree
        Lawyer lawyer = bookingService.resolveCallerLawyer(principal);
        if (lawyer == null) {
            return ResponseEntity.status(403).body(ApiResponse.error("Not an active lawyer"));
        }
        
        List<AdvocateBooking> bookings = bookingService.getLawyerBookings(lawyer.getId());
        List<BookingResponse> responses = bookings.stream()
            .map(BookingResponse::new)
            .collect(Collectors.toList());
        
        return ResponseEntity.ok(ApiResponse.success(responses));
    }

    @PutMapping("/advocate/bookings/{id}/accept")
    public ResponseEntity<ApiResponse<BookingResponse>> acceptBooking(
            @PathVariable String id,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {
        
        try {
            AdvocateBooking booking = bookingService.acceptBooking(id, principal);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(ApiResponse.success("Booking accepted", new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    @PutMapping("/advocate/bookings/{id}/complete")
    public ResponseEntity<ApiResponse<BookingResponse>> completeBooking(
            @PathVariable String id,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {
        
        try {
            AdvocateBooking booking = bookingService.completeBooking(id, principal);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(ApiResponse.success("Booking completed", new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Review item 1049: the assigned advocate declines a request they cannot take.
     * Body is optional: {"reason": "..."}. A wrong status is a 409 rather than a
     * 400, because the request is well formed but no longer declinable.
     */
    @PutMapping("/advocate/bookings/{id}/decline")
    public ResponseEntity<ApiResponse<BookingResponse>> declineBooking(
            @PathVariable String id,
            @RequestBody(required = false) Map<String, Object> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        if (body != null && body.get("reason") != null && !(body.get("reason") instanceof String)) {
            return ResponseEntity.badRequest().body(ApiResponse.error("reason must be text"));
        }
        String reason = body == null ? null : asString(body.get("reason"));
        try {
            AdvocateBooking booking = bookingService.declineBooking(id, principal, reason);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(
                ApiResponse.success("Consultation declined", new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(409).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Review item 1049: the assigned advocate moves a consultation. Body:
     * {"scheduledStartsAt": <epoch millis>, "scheduledEndsAt": <epoch millis>,
     * "reason": "..."}. Same window and conflict rules as the client's own
     * reschedule; the booking returns to requested so the change is visible to
     * both sides instead of looking already agreed.
     */
    @PutMapping("/advocate/bookings/{id}/reschedule")
    public ResponseEntity<ApiResponse<BookingResponse>> rescheduleByAdvocate(
            @PathVariable String id,
            @RequestBody(required = false) Map<String, Object> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal) throws ExecutionException, InterruptedException {

        if (body != null && body.get("reason") != null && !(body.get("reason") instanceof String)) {
            return ResponseEntity.badRequest().body(ApiResponse.error("reason must be text"));
        }
        Long scheduledStartsAt = body == null ? null : asLong(body.get("scheduledStartsAt"));
        Long scheduledEndsAt = body == null ? null : asLong(body.get("scheduledEndsAt"));
        String reason = body == null ? null : asString(body.get("reason"));
        try {
            AdvocateBooking booking = bookingService.rescheduleByAdvocate(
                id, principal, scheduledStartsAt, scheduledEndsAt, reason);
            if (booking == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.ok(ApiResponse.success(
                "Consultation moved to a new time and awaits acceptance",
                new BookingResponse(booking)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(409).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    private static String asString(Object value) {
        return value instanceof String ? (String) value : null;
    }

    /** Epoch millis arrive as a JSON number; a numeric string is tolerated. */
    private static Long asLong(Object value) {
        if (value instanceof Number) {
            return ((Number) value).longValue();
        }
        if (value instanceof String) {
            try {
                return Long.parseLong(((String) value).trim());
            } catch (NumberFormatException ignored) {
                return null;
            }
        }
        return null;
    }
}
