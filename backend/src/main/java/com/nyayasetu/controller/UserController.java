package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.PhoneClaimRequest;
import com.nyayasetu.dto.PhoneClaimResponse;
import com.nyayasetu.dto.PhoneLookupResponse;
import com.nyayasetu.service.PhoneService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.concurrent.ExecutionException;

/**
 * Account-level endpoints that belong to no single role (defect 1044).
 *
 * Both paths fall under SecurityConfig's .anyRequest().authenticated(), so a
 * bearer token is required without any new matcher. An anonymous Firebase
 * account is refused explicitly because it has no stable identity to link a
 * number to.
 */
@RestController
@RequestMapping("/api/users")
public class UserController {

    private final PhoneService phoneService;

    public UserController(PhoneService phoneService) {
        this.phoneService = phoneService;
    }

    /**
     * Body: {"phone": "..."}. Normalised to E.164 and claimed for the caller.
     *
     * 409 when another account already holds the number, 400 when the input is
     * not a usable mobile number.
     */
    @PostMapping("/claim-phone")
    public ResponseEntity<ApiResponse<PhoneClaimResponse>> claimPhone(
            @RequestBody(required = false) PhoneClaimRequest request,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (principal == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.<PhoneClaimResponse>error("Sign in to link a mobile number"));
        }
        if (isAnonymous(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.<PhoneClaimResponse>error(
                            "Sign in with an account to link a mobile number"));
        }
        String phone = request != null ? request.getPhone() : null;
        try {
            PhoneClaimResponse response = phoneService.claim(principal.getUid(), principal.getEmail(), phone);
            return ResponseEntity.ok(
                    ApiResponse.success("Mobile number linked to your account", response));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.<PhoneClaimResponse>error(e.getMessage()));
        } catch (IllegalStateException e) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(ApiResponse.<PhoneClaimResponse>error(e.getMessage()));
        }
    }

    /**
     * Answers mine/taken only. It never reports which other account holds a
     * number, so it cannot be used to enumerate users.
     */
    @GetMapping("/phones/{e164}")
    public ResponseEntity<ApiResponse<PhoneLookupResponse>> lookupPhone(
            @PathVariable String e164,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {
        if (principal == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.<PhoneLookupResponse>error("Sign in to check a mobile number"));
        }
        try {
            PhoneLookupResponse response = phoneService.lookup(principal.getUid(), e164);
            return ResponseEntity.ok(ApiResponse.success(response));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.<PhoneLookupResponse>error(e.getMessage()));
        }
    }

    /**
     * An anonymous Firebase session has no email or durable identity, so it must
     * not be able to reserve a mobile number.
     */
    private static boolean isAnonymous(FirebaseUserPrincipal principal) {
        if (principal.getToken() == null) {
            return false;
        }
        Object firebase = principal.getToken().getClaims().get("firebase");
        if (firebase instanceof Map<?, ?> claims) {
            return "anonymous".equals(claims.get("sign_in_provider"));
        }
        return false;
    }
}
