package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.AdminBookingView;
import com.nyayasetu.dto.AdminSummary;
import com.nyayasetu.dto.AdminUserSummary;
import com.nyayasetu.dto.AdminWithdrawalView;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.service.AdminOperationsService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutionException;

/**
 * Operations console for the admin surface (defect 1036).
 *
 * /api/admin/** is already gated to ROLE_ADMIN by SecurityConfig. Every method
 * repeats the isAdmin(principal) check from AdminController anyway, so a future
 * matcher change cannot silently open account data, consultations or
 * settlements to any signed-in account.
 *
 * Nothing here filters in Firestore beyond a single-field read: the whole set
 * is read and narrowed in Java, so no composite index has to be deployed first.
 */
@RestController
@RequestMapping("/api/admin")
public class AdminOperationsController {

    private final AdminOperationsService adminOperationsService;

    public AdminOperationsController(AdminOperationsService adminOperationsService) {
        this.adminOperationsService = adminOperationsService;
    }

    @GetMapping("/users")
    public ResponseEntity<ApiResponse<List<AdminUserSummary>>> getUsers(
            @RequestParam(name = "q", required = false) String q,
            @RequestParam(name = "limit", required = false) Integer limit,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<List<AdminUserSummary>>error("Admin access required"));
        }
        return ResponseEntity.ok(ApiResponse.success(adminOperationsService.listUsers(q, limit)));
    }

    @GetMapping("/bookings")
    public ResponseEntity<ApiResponse<List<AdminBookingView>>> getBookings(
            @RequestParam(name = "status", required = false) String status,
            @RequestParam(name = "lawyerId", required = false) String lawyerId,
            @RequestParam(name = "mode", required = false) String mode,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<List<AdminBookingView>>error("Admin access required"));
        }
        return ResponseEntity.ok(ApiResponse.success(
                adminOperationsService.listBookings(status, lawyerId, mode)));
    }

    @GetMapping("/withdrawals")
    public ResponseEntity<ApiResponse<List<AdminWithdrawalView>>> getWithdrawals(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<List<AdminWithdrawalView>>error("Admin access required"));
        }
        return ResponseEntity.ok(ApiResponse.success(adminOperationsService.listWithdrawals()));
    }

    /**
     * Body: {"status": "APPROVED" | "REJECTED" | "PAID" | "REQUESTED",
     *        "reviewNote": "..."}.
     *
     * 400 for a status the lifecycle does not allow, 404 for an unknown id.
     */
    @PutMapping("/withdrawals/{id}")
    public ResponseEntity<ApiResponse<AdminWithdrawalView>> updateWithdrawal(
            @PathVariable String id,
            @RequestBody Map<String, String> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<AdminWithdrawalView>error("Admin access required"));
        }
        try {
            AdminWithdrawalView updated = adminOperationsService.updateWithdrawalStatus(
                    id, body.get("status"), body.get("reviewNote"), principal.getEmail());
            if (updated == null) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiResponse.<AdminWithdrawalView>error("Withdrawal request not found"));
            }
            return ResponseEntity.ok(
                    ApiResponse.success("Withdrawal request updated to " + updated.getStatus(), updated));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.<AdminWithdrawalView>error(e.getMessage()));
        }
    }

    @GetMapping("/summary")
    public ResponseEntity<ApiResponse<AdminSummary>> getSummary(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<AdminSummary>error("Admin access required"));
        }
        return ResponseEntity.ok(ApiResponse.success(adminOperationsService.summary()));
    }

    /** Same defence in depth as AdminController: the verified token must carry admin=true. */
    private boolean isAdmin(FirebaseUserPrincipal principal) {
        return principal != null
                && principal.getToken() != null
                && Boolean.TRUE.equals(principal.getToken().getClaims().get("admin"));
    }
}
