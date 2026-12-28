package com.nyayasetu.service;

import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.UserRecord;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Review item 1055: the operator bootstrap path for the reviewer claim.
 *
 * The reviewer surface is a Firebase custom claim {@code admin: true}, not a
 * stored role, and it could not be set from a workstation at all: the public
 * identitytoolkit accounts:update endpoint rejects customAttributes, the admin
 * v1/v2 endpoint is not reachable with the available account, and impersonating
 * the runtime service account is denied. What does work is the deployed
 * service, which already runs as a service account with the Firebase Admin SDK.
 * So the backend itself sets the claim, guarded by a shared secret that only the
 * orchestrator holds.
 *
 * Nothing here invents an admin role: the claim is the same one
 * FirebaseTokenFilter already reads, so the three enforcement points (filter
 * authority, client AuthService.isAdmin, GoRouter redirect) stay in sync.
 */
@Service
public class OperatorService {

    /** Actor recorded on the audit rows written from this path; there is no signed-in user. */
    public static final String OPERATOR_ACTOR = "operator-bootstrap";

    private final FirebaseAuth firebaseAuth;
    private final AuditService auditService;

    /**
     * Shared secret gating /api/operator/**. Unset or blank means the whole
     * bootstrap surface is disabled, which is the safe default.
     */
    @Value("${OPERATOR_BOOTSTRAP_SECRET:}")
    private String bootstrapSecret;

    public OperatorService(FirebaseAuth firebaseAuth, AuditService auditService) {
        this.firebaseAuth = firebaseAuth;
        this.auditService = auditService;
    }

    /** False when the service was deployed without OPERATOR_BOOTSTRAP_SECRET. */
    public boolean isEnabled() {
        return bootstrapSecret != null && !bootstrapSecret.isBlank();
    }

    /**
     * Constant-time comparison of the presented header against the configured
     * secret, so a caller cannot learn the secret byte by byte from timings.
     */
    public boolean secretMatches(String presented) {
        if (!isEnabled() || presented == null) {
            return false;
        }
        byte[] expected = bootstrapSecret.trim().getBytes(StandardCharsets.UTF_8);
        byte[] actual = presented.trim().getBytes(StandardCharsets.UTF_8);
        return MessageDigest.isEqual(expected, actual);
    }

    /**
     * Sets {@code admin} on the account's custom claims and leaves every other
     * claim untouched, because overwriting the whole map would silently drop
     * whatever else the account carries. The new value only reaches the app on
     * the next token refresh - the claim is baked into the ID token.
     *
     * @throws FirebaseAuthException when Firebase cannot resolve or update the
     *         account; USER_NOT_FOUND means no such email registered.
     */
    public Map<String, Object> applyAdminClaim(String email, boolean grant) throws FirebaseAuthException {
        String wanted = email == null ? "" : email.trim();
        if (wanted.isEmpty()) {
            throw new IllegalArgumentException("An email is required");
        }

        UserRecord user = firebaseAuth.getUserByEmail(wanted);

        Map<String, Object> claims = new HashMap<>();
        Map<String, Object> existing = user.getCustomClaims();
        int preserved = 0;
        if (existing != null) {
            claims.putAll(existing);
            preserved = existing.size();
        }
        claims.put("admin", grant);

        firebaseAuth.setCustomUserClaims(user.getUid(), claims);

        String accountEmail = user.getEmail() != null ? user.getEmail() : wanted;
        auditService.logEvent(OPERATOR_ACTOR, OPERATOR_ACTOR,
                grant ? "admin_claim_granted" : "admin_claim_revoked",
                "user", user.getUid(),
                "Reviewer claim set to " + grant + " for " + accountEmail
                        + " via operator bootstrap; takes effect on that account's next token refresh");

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("uid", user.getUid());
        result.put("email", accountEmail);
        result.put("admin", grant);
        result.put("otherClaimsPreserved", preserved);
        return result;
    }
}
