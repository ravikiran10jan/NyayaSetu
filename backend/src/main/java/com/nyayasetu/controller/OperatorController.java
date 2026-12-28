package com.nyayasetu.controller;

import com.google.firebase.auth.FirebaseAuthException;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.service.OperatorService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/**
 * Review item 1055: operator bootstrap for the reviewer claim.
 *
 * GRANTING THE CLAIM FROM A WORKSTATION DOES NOT WORK. Every documented route
 * was tried from this machine and failed: the public identitytoolkit
 * accounts:update rejects customAttributes with INVALID_REQ_TYPE, the v1/v2
 * projects/.../accounts:update endpoint answers 404/403, and service-account
 * impersonation of the runtime account is denied. The deployed service, on the
 * other hand, runs as a service account with the Firebase Admin SDK, so it can
 * set custom claims. That is what these two endpoints are for.
 *
 * The gate is a shared secret header, not a Firebase user: there is no token to
 * verify on this call path, which is why SecurityConfig permits /api/operator/**
 * and every branch below refuses before touching Firebase. The secret itself is
 * never echoed in a response or in an audit row.
 */
@RestController
@RequestMapping("/api/operator")
public class OperatorController {

    /** Header carrying the OPERATOR_BOOTSTRAP_SECRET value. */
    public static final String SECRET_HEADER = "X-Operator-Secret";

    private static final String DISABLED_MESSAGE =
            "Operator bootstrap is disabled: this service has no OPERATOR_BOOTSTRAP_SECRET set";

    private final OperatorService operatorService;

    public OperatorController(OperatorService operatorService) {
        this.operatorService = operatorService;
    }

    /**
     * Body: {"email": "superadmin@nyayasetu.com"} -> the account's next ID token
     * carries admin=true.
     */
    @PostMapping("/claim-admin")
    public ResponseEntity<ApiResponse<Map<String, Object>>> claimAdmin(
            @RequestHeader(name = SECRET_HEADER, required = false) String secret,
            @RequestBody(required = false) Map<String, Object> body) {
        return apply(true, secret, body);
    }

    /**
     * Body: {"email": "..."} -> admin=false. Kept alongside the grant so the
     * claim can be withdrawn through the same guard instead of lingering.
     */
    @PostMapping("/revoke-admin")
    public ResponseEntity<ApiResponse<Map<String, Object>>> revokeAdmin(
            @RequestHeader(name = SECRET_HEADER, required = false) String secret,
            @RequestBody(required = false) Map<String, Object> body) {
        return apply(false, secret, body);
    }

    private ResponseEntity<ApiResponse<Map<String, Object>>> apply(
            boolean grant, String secret, Map<String, Object> body) {

        if (!operatorService.isEnabled()) {
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(ApiResponse.error(DISABLED_MESSAGE));
        }
        if (!operatorService.secretMatches(secret)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error("A valid " + SECRET_HEADER + " header is required"));
        }

        String email = asEmail(body == null ? null : body.get("email"));
        if (email == null) {
            return ResponseEntity.badRequest()
                    .body(ApiResponse.error("A JSON body carrying \"email\" is required"));
        }

        try {
            Map<String, Object> result = operatorService.applyAdminClaim(email, grant);
            String message = grant
                    ? "Reviewer claim granted to " + email
                            + ". It is honoured from that account's next token refresh."
                    : "Reviewer claim revoked for " + email
                            + ". That account loses the reviewer surface on its next token refresh.";
            return ResponseEntity.ok(ApiResponse.success(message, result));
        } catch (FirebaseAuthException e) {
            if ("USER_NOT_FOUND".equals(e.getErrorCode())) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiResponse.error("No Firebase account exists for " + email));
            }
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY)
                    .body(ApiResponse.error("Firebase rejected the claim update: " + e.getErrorCode()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(e.getMessage()));
        }
    }

    /** Mailbox only: a value that is not an email is refused rather than looked up. */
    private static String asEmail(Object value) {
        if (!(value instanceof String)) {
            return null;
        }
        String email = ((String) value).trim();
        if (email.isEmpty() || !email.contains("@") || email.indexOf(' ') >= 0) {
            return null;
        }
        return email;
    }
}
