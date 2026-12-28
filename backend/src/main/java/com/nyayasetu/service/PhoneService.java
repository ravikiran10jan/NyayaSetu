package com.nyayasetu.service;

import com.nyayasetu.dto.PhoneClaimResponse;
import com.nyayasetu.dto.PhoneLookupResponse;
import com.nyayasetu.model.PhoneIndex;
import com.nyayasetu.repository.PhoneIndexRepository;
import org.springframework.stereotype.Service;

import java.util.concurrent.ExecutionException;

/**
 * Server-authoritative mobile-number claim (defect 1044).
 *
 * The number used to live only in users/{uid}.phone, written by the Flutter
 * client with no uniqueness check anywhere, so one number could be accepted on
 * a client account and on an advocate account. The claim flow below is the only
 * writer that enforces uniqueness, and it does so through the Admin SDK because
 * users documents are owner-read only and Firestore rules structurally cannot
 * compare one account's field against another's.
 */
@Service
public class PhoneService {

    static final String INVALID_NUMBER = "Enter a valid mobile number";
    static final String ALREADY_LINKED =
            "This mobile number is already linked to another account. "
                    + "Sign in to that account or use a different number.";

    private static final String INDIA_PREFIX = "+91";
    private static final int E164_MIN_DIGITS = 8;
    private static final int E164_MAX_DIGITS = 15;

    private final PhoneIndexRepository phoneIndexRepository;

    public PhoneService(PhoneIndexRepository phoneIndexRepository) {
        this.phoneIndexRepository = phoneIndexRepository;
    }

    /**
     * Claims the number for the caller.
     *
     * @throws IllegalArgumentException when the number is not a usable mobile
     *                                  number (the caller answers 400)
     * @throws IllegalStateException    when another account already holds it
     *                                  (the caller answers 409)
     */
    public PhoneClaimResponse claim(String uid, String email, String rawPhone)
            throws ExecutionException, InterruptedException {
        String e164 = normalise(rawPhone);
        PhoneIndexRepository.ClaimOutcome outcome = phoneIndexRepository.claim(
                e164, uid, email != null ? email : "");
        if (outcome == PhoneIndexRepository.ClaimOutcome.TAKEN) {
            // The message names no account and no number: it must not become a
            // way to find out who owns a number.
            throw new IllegalStateException(ALREADY_LINKED);
        }

        PhoneIndex stored = phoneIndexRepository.find(e164);
        Long claimedAt = stored != null && stored.getClaimedAt() != null
                ? stored.getClaimedAt()
                : System.currentTimeMillis();
        return new PhoneClaimResponse(e164, mask(e164), claimedAt);
    }

    /**
     * Whether the caller's own account holds the number.
     *
     * Only the two booleans are answered; which other account holds a number is
     * never returned, so this cannot be used to enumerate users.
     */
    public PhoneLookupResponse lookup(String uid, String rawPhone)
            throws ExecutionException, InterruptedException {
        String e164 = normalise(rawPhone);
        PhoneIndex stored = phoneIndexRepository.find(e164);
        boolean taken = stored != null;
        boolean mine = taken && uid != null && uid.equals(stored.getUid());
        return new PhoneLookupResponse(mine, taken, mask(e164));
    }

    /**
     * Normalises to E.164.
     *
     * Spaces, dashes and brackets are decoration and are dropped; a bare
     * 10-digit Indian number is given +91, so is an 11-digit one carrying the
     * trunk 0, and a 12-digit one already starting 91. Anything else must be a
     * leading + followed by 8 to 15 digits.
     */
    static String normalise(String rawPhone) {
        if (rawPhone == null) {
            throw new IllegalArgumentException(INVALID_NUMBER);
        }
        String trimmed = rawPhone.trim();
        if (trimmed.isEmpty()) {
            throw new IllegalArgumentException(INVALID_NUMBER);
        }

        StringBuilder digits = new StringBuilder();
        for (int index = 0; index < trimmed.length(); index++) {
            char character = trimmed.charAt(index);
            if (character >= '0' && character <= '9') {
                digits.append(character);
            } else if (character == ' ' || character == '-' || character == '(' || character == ')') {
                continue;
            } else if (character == '+' && index == 0) {
                continue;
            } else {
                throw new IllegalArgumentException(INVALID_NUMBER);
            }
        }

        String national = digits.toString();
        if (trimmed.charAt(0) == '+') {
            if (national.length() < E164_MIN_DIGITS || national.length() > E164_MAX_DIGITS) {
                throw new IllegalArgumentException(INVALID_NUMBER);
            }
            if (national.charAt(0) == '0') {
                // A trunk prefix has no meaning inside an international number.
                throw new IllegalArgumentException(INVALID_NUMBER);
            }
            return "+" + national;
        }
        if (national.length() == 10) {
            return INDIA_PREFIX + national;
        }
        if (national.length() == 11 && national.charAt(0) == '0') {
            return INDIA_PREFIX + national.substring(1);
        }
        if (national.length() == 12 && national.startsWith("91")) {
            return "+" + national;
        }
        throw new IllegalArgumentException(INVALID_NUMBER);
    }

    /**
     * Masks all but the last four digits. Used wherever a number has to be
     * echoed back outside the owning account's own response body.
     */
    static String mask(String e164) {
        if (e164 == null) {
            return "";
        }
        String digits = e164.startsWith("+") ? e164.substring(1) : e164;
        if (digits.length() <= 4) {
            return "****";
        }
        String lastFour = digits.substring(digits.length() - 4);
        String countryCode = digits.length() >= 11 ? digits.substring(0, digits.length() - 10) : "";
        return countryCode.isEmpty() ? "****" + lastFour : "+" + countryCode + " ****" + lastFour;
    }
}
