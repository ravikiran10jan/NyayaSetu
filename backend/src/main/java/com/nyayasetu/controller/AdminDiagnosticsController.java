package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.WhoAmIResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Review item 1055: the console's self-check.
 *
 * A reviewer needs to know whether the token it holds really carries the admin
 * claim before it trusts a blank screen. GET /api/admin/whoami answers that:
 * 200 only when the verified token claims admin, 403 for every other caller.
 *
 * Kept in its own controller so the accounts, consultations and settlements
 * endpoints stay untouched.
 */
@RestController
@RequestMapping("/api/admin")
public class AdminDiagnosticsController {

    /**
     * 200 {"success":true,"message":"...","data":{"uid","email","admin","role"}}
     * 403 for a signed-in account without the claim.
     */
    @GetMapping("/whoami")
    public ResponseEntity<ApiResponse<WhoAmIResponse>> whoAmI(
            @AuthenticationPrincipal FirebaseUserPrincipal principal) {

        if (!isAdmin(principal)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error("Admin access required"));
        }

        WhoAmIResponse who = new WhoAmIResponse(
                principal.getUid(), principal.getEmail(), true, "ADMIN");
        return ResponseEntity.ok(ApiResponse.success(
                "This token carries the admin claim", who));
    }

    /** Same defence in depth as AdminController: the verified token must say admin=true. */
    private boolean isAdmin(FirebaseUserPrincipal principal) {
        return principal != null
                && principal.getToken() != null
                && Boolean.TRUE.equals(principal.getToken().getClaims().get("admin"));
    }
}
