package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.WalletResponse;
import com.nyayasetu.dto.WithdrawalRequest;
import com.nyayasetu.dto.WithdrawalResponse;
import com.nyayasetu.service.WalletService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.concurrent.ExecutionException;

/**
 * Advocate wallet endpoints. All three resolve the advocate from the
 * authenticated account's email, exactly like /api/advocate/bookings.
 *
 * Withdrawals are a request tracker: POST stores a REQUESTED row for manual
 * review and never triggers an automatic payout.
 */
@RestController
@RequestMapping("/api/advocate/wallet")
public class WalletController {

    private final WalletService walletService;

    public WalletController(WalletService walletService) {
        this.walletService = walletService;
    }

    @GetMapping
    public ResponseEntity<ApiResponse<WalletResponse>> getWallet(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        try {
            return ResponseEntity.ok(ApiResponse.success(walletService.getWallet(principal.getEmail())));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        }
    }

    @GetMapping("/withdrawals")
    public ResponseEntity<ApiResponse<List<WithdrawalResponse>>> getWithdrawals(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        try {
            return ResponseEntity.ok(ApiResponse.success(walletService.getWithdrawals(principal.getEmail())));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        }
    }

    @PostMapping("/withdrawals")
    public ResponseEntity<ApiResponse<WithdrawalResponse>> requestWithdrawal(
            @RequestBody WithdrawalRequest request,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        try {
            WithdrawalResponse response = walletService.requestWithdrawal(
                    principal.getEmail(), principal.getUid(), request.getAmount(), request.getNote());
            return ResponseEntity.status(201)
                    .body(ApiResponse.success("Withdrawal request submitted for review", response));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(409).body(ApiResponse.error(e.getMessage()));
        }
    }
}
