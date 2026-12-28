package com.nyayasetu.service;

import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.UserRecord;
import com.nyayasetu.dto.LawyerApplicationRequest;
import com.nyayasetu.dto.LawyerReviewResult;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.repository.LawyerRepository;
import com.nyayasetu.repository.UserProfileRepository;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.concurrent.ExecutionException;

@Service
public class LawyerService {

    /** Upper bound on a believable career span, in years. */
    private static final int MAX_EXPERIENCE_YEARS = 60;

    /**
     * Review item 1054: a profile with no charges at all was publishable, so
     * neither side knew what a consultation costs. Both the application and every
     * later rate change have to leave at least one real per-minute figure.
     */
    private static final String MANDATORY_RATES_MESSAGE =
            "Set your consultation charges: at least one of chat or call must be a per-minute rate above zero,"
            + " so clients know what a consultation costs.";

    private final LawyerRepository lawyerRepository;
    private final UserProfileRepository userProfileRepository;
    private final FirebaseAuth firebaseAuth;

    public LawyerService(LawyerRepository lawyerRepository,
                         UserProfileRepository userProfileRepository,
                         FirebaseAuth firebaseAuth) {
        this.lawyerRepository = lawyerRepository;
        this.userProfileRepository = userProfileRepository;
        this.firebaseAuth = firebaseAuth;
    }

    public Lawyer submitApplication(LawyerApplicationRequest request) throws ExecutionException, InterruptedException {
        Lawyer lawyer = new Lawyer();
        lawyer.setName(request.getName());
        lawyer.setEmail(request.getEmail());
        lawyer.setBarCouncil(request.getBarCouncil());
        lawyer.setEnrolmentNumber(request.getEnrolmentNumber());
        lawyer.setJurisdictionState(request.getJurisdictionState());
        lawyer.setCity(request.getCity());
        lawyer.setPracticeAreas(request.getPracticeAreas());
        lawyer.setLanguages(request.getLanguages());
        // Rates are declared by the applicant. pricePerMinute stays populated as
        // the lower of the two so older listing code keeps showing a real figure.
        lawyer.setChatRatePerMinute(sanitizeRate(request.getChatRatePerMinute()));
        lawyer.setCallRatePerMinute(sanitizeRate(request.getCallRatePerMinute()));
        // Review item 1054: an advocate cannot be published with no charges at
        // all, so the application must carry at least one real rate.
        requireAtLeastOneRate(lawyer.getChatRatePerMinute(), lawyer.getCallRatePerMinute());
        lawyer.setFreeFirstConsultation(Boolean.TRUE.equals(request.getFreeFirstConsultation()));
        lawyer.setPricePerMinute(lowestRate(lawyer.getChatRatePerMinute(), lawyer.getCallRatePerMinute()));
        lawyer.setRating(0.0);
        // Declared by the applicant rather than assumed: the directory shows
        // this figure, so dropping it left every advocate listed as "0 yrs exp".
        lawyer.setYearsOfExperience(sanitizeExperience(request.getYearsOfExperience()));
        lawyer.setIsAvailable(true);
        lawyer.setStatus("pending");
        lawyer.setCreatedAt(System.currentTimeMillis());
        lawyer.setUpdatedAt(System.currentTimeMillis());

        return lawyerRepository.save(lawyer);
    }

    /** The applicant's own record, whatever its review state. */
    public Lawyer getApplicationByEmail(String email) throws ExecutionException, InterruptedException {
        if (email == null || email.isBlank()) {
            return null;
        }
        return lawyerRepository.findByEmail(email);
    }

    /**
     * Updates the consultation charges an advocate advertises.
     *
     * Only the advocate who owns the record (matched on account email) or an
     * admin may change them; pricePerMinute is kept in step with the two rates.
     */
    public Lawyer updateRates(String id, Double chatRate, Double callRate,
                              Boolean freeFirstConsultation, Boolean isAvailable)
            throws ExecutionException, InterruptedException {
        Lawyer lawyer = lawyerRepository.findById(id);
        if (lawyer == null) {
            return null;
        }
        if (chatRate != null) {
            lawyer.setChatRatePerMinute(sanitizeRate(chatRate));
        }
        if (callRate != null) {
            lawyer.setCallRatePerMinute(sanitizeRate(callRate));
        }
        if (freeFirstConsultation != null) {
            lawyer.setFreeFirstConsultation(freeFirstConsultation);
        }
        if (isAvailable != null) {
            lawyer.setIsAvailable(isAvailable);
        }
        // Review item 1054: the record must keep at least one real charge, even
        // when only the availability flag or the free first flag was being changed.
        requireAtLeastOneRate(lawyer.getChatRatePerMinute(), lawyer.getCallRatePerMinute());
        lawyer.setPricePerMinute(lowestRate(lawyer.getChatRatePerMinute(), lawyer.getCallRatePerMinute()));
        lawyer.setUpdatedAt(System.currentTimeMillis());
        return lawyerRepository.update(lawyer);
    }

    /**
     * Review item 1054: at least one of the two advertised rates has to be a
     * per-minute figure above zero. Nothing here changes
     * {@link #sanitizeRate(Double)}: a negative or absurd charge is still clamped
     * to a sane number, and this only refuses a profile that would end up with no
     * price at all.
     */
    private static void requireAtLeastOneRate(Double chatRate, Double callRate) {
        double chat = chatRate != null ? chatRate : 0.0;
        double call = callRate != null ? callRate : 0.0;
        if (chat <= 0 && call <= 0) {
            throw new IllegalArgumentException(MANDATORY_RATES_MESSAGE);
        }
    }

    /**
     * Null, negative or absurd experience is normalised rather than trusted:
     * 0 means "not specified" and is what an omission stores, so applications
     * that never sent the field keep working unchanged.
     */
    private static Integer sanitizeExperience(Integer years) {
        if (years == null || years < 0) {
            return 0;
        }
        return Math.min(years, MAX_EXPERIENCE_YEARS);
    }

    /** Rejects negative or absurd charges instead of trusting the client. */
    private static Double sanitizeRate(Double rate) {
        if (rate == null) {
            return 0.0;
        }
        if (rate.isNaN() || rate < 0) {
            return 0.0;
        }
        return Math.min(rate, 10000.0);
    }

    private static Double lowestRate(Double chatRate, Double callRate) {
        double chat = chatRate != null ? chatRate : 0.0;
        double call = callRate != null ? callRate : 0.0;
        if (chat <= 0) {
            return Math.max(call, 0.0);
        }
        if (call <= 0) {
            return chat;
        }
        return Math.min(chat, call);
    }

    public List<Lawyer> getActiveLawyers() throws ExecutionException, InterruptedException {
        return lawyerRepository.findByStatus("active");
    }

    public List<Lawyer> getActiveLawyersByPracticeArea(String practiceArea) throws ExecutionException, InterruptedException {
        return lawyerRepository.findByPracticeAreaAndStatus(practiceArea, "active");
    }

    public List<Lawyer> getActiveLawyersByLanguage(String language) throws ExecutionException, InterruptedException {
        return lawyerRepository.findByLanguageAndStatus(language, "active");
    }

    public Lawyer getLawyerById(String id) throws ExecutionException, InterruptedException {
        return lawyerRepository.findById(id);
    }

    public List<Lawyer> getAllLawyers() throws ExecutionException, InterruptedException {
        return lawyerRepository.findAll();
    }

    /**
     * Records a review decision and reconciles the applicant's account with it.
     * Approving publishes the profile and promotes the matching Firebase user to
     * a verified advocate; rejecting or suspending withdraws that badge.
     */
    public LawyerReviewResult updateLawyerStatus(String id, String status, String verificationNote, String reviewedBy)
            throws ExecutionException, InterruptedException {
        Lawyer lawyer = lawyerRepository.findById(id);
        if (lawyer == null) {
            return null;
        }

        lawyer.setStatus(status);
        lawyer.setVerificationNote(verificationNote);
        lawyer.setReviewedBy(reviewedBy);
        lawyer.setReviewedAt(System.currentTimeMillis());
        lawyer.setUpdatedAt(System.currentTimeMillis());

        if ("active".equals(status)) {
            lawyer.setVerifiedAt(System.currentTimeMillis());
        }

        Lawyer saved = lawyerRepository.update(lawyer);
        return syncAccount(saved, status);
    }

    /** Combines the account outcome and the operator-facing explanation. */
    private LawyerReviewResult syncAccount(Lawyer lawyer, String status) {
        String email = lawyer.getEmail();
        if (email == null || email.isBlank()) {
            return new LawyerReviewResult(lawyer, false,
                    "Saved, but the application has no email so no account could be linked.");
        }

        try {
            UserRecord user = firebaseAuth.getUserByEmail(email);
            if ("active".equals(status)) {
                userProfileRepository.grantAdvocateRole(user.getUid(), lawyer.getId());
                return new LawyerReviewResult(lawyer, true,
                        "Approved, and " + email + " now has verified advocate access.");
            }
            userProfileRepository.revokeVerification(user.getUid(), status);
            return new LawyerReviewResult(lawyer, true,
                    "Saved as " + status + ", and verified access for " + email + " was withdrawn.");
        } catch (FirebaseAuthException e) {
            if ("active".equals(status)) {
                return new LawyerReviewResult(lawyer, false,
                        "Approved and listed, but no account exists for " + email
                                + " yet. Once they register with this email, run Approve again so the"
                                + " verified badge is granted.");
            }
            return new LawyerReviewResult(lawyer, false,
                    "Saved as " + status + ". No account exists for " + email + ".");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return new LawyerReviewResult(lawyer, false,
                    "Saved as " + status + ", but the profile update for " + email + " was interrupted. Re-run the review.");
        } catch (ExecutionException e) {
            return new LawyerReviewResult(lawyer, false,
                    "Saved as " + status + ", but the profile update for " + email + " failed. Re-run the review.");
        }
    }
}
