package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.ClientWalletResponse;
import com.nyayasetu.dto.PaymentRecordRequest;
import com.nyayasetu.dto.PaymentRecordResponse;
import com.nyayasetu.service.ClientWalletService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.concurrent.ExecutionException;

/**
 * Client wallet endpoints.
 *
 * Review item 1052: the advocate wallet reports earnings and withdrawals, while a
 * client had no view of their own charges. No payment gateway is integrated, so
 * recording a payment here keeps a record of money already paid; the server still
 * validates the method, the reference and the amount against the consultation.
 */
@RestController
@RequestMapping("/api/client/wallet")
public class ClientWalletController {

    private final ClientWalletService clientWalletService;

    public ClientWalletController(ClientWalletService clientWalletService) {
        this.clientWalletService = clientWalletService;
    }

    @GetMapping
    public ResponseEntity<ApiResponse<ClientWalletResponse>> getWallet(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        try {
            return ResponseEntity.ok(ApiResponse.success(clientWalletService.getWallet(principal)));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        }
    }

    /**
     * Body: {"bookingId": "...", "amount": 123.0, "method": "upi", "reference": "..."}.
     * 404 for an unknown booking, 403 for someone else's, 400 for a bad method,
     * missing reference or an amount that does not match the charge, and 409 when
     * the consultation is not confirmed or already has a payment recorded.
     */
    @PostMapping("/payments")
    public ResponseEntity<ApiResponse<PaymentRecordResponse>> recordPayment(
            @RequestBody PaymentRecordRequest request,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        try {
            PaymentRecordResponse response = clientWalletService.recordPayment(
                    principal, request.getBookingId(), request.getAmount(),
                    request.getMethod(), request.getReference());
            if (response == null) {
                return ResponseEntity.status(404).body(ApiResponse.error("Booking not found"));
            }
            return ResponseEntity.status(201).body(ApiResponse.success("Payment recorded", response));
        } catch (SecurityException e) {
            return ResponseEntity.status(403).body(ApiResponse.error(e.getMessage()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(409).body(ApiResponse.error(e.getMessage()));
        }
    }
}
