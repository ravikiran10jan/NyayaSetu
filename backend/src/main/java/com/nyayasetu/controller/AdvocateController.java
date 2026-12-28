package com.nyayasetu.controller;

import com.nyayasetu.config.FirebaseUserPrincipal;
import com.nyayasetu.dto.ApiResponse;
import com.nyayasetu.dto.LawyerApplicationRequest;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.service.LawyerService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutionException;

@RestController
@RequestMapping("/api")
public class AdvocateController {

    private final LawyerService lawyerService;

    public AdvocateController(LawyerService lawyerService) {
        this.lawyerService = lawyerService;
    }

    @GetMapping("/advocates")
    public ResponseEntity<ApiResponse<List<Lawyer>>> getActiveLawyers(
            @RequestParam(required = false) String area,
            @RequestParam(required = false) String language,
            @RequestParam(required = false) String search) throws ExecutionException, InterruptedException {
        
        List<Lawyer> lawyers;
        
        if (area != null && !area.isEmpty()) {
            lawyers = lawyerService.getActiveLawyersByPracticeArea(area);
        } else if (language != null && !language.isEmpty()) {
            lawyers = lawyerService.getActiveLawyersByLanguage(language);
        } else {
            lawyers = lawyerService.getActiveLawyers();
        }
        
        // TODO: Implement search filtering if needed
        
        return ResponseEntity.ok(ApiResponse.success(lawyers));
    }

    @GetMapping("/advocates/{id}")
    public ResponseEntity<ApiResponse<Lawyer>> getLawyerById(@PathVariable String id) 
            throws ExecutionException, InterruptedException {
        
        Lawyer lawyer = lawyerService.getLawyerById(id);
        if (lawyer == null) {
            return ResponseEntity.status(404).body(ApiResponse.error("Lawyer not found"));
        }
        
        return ResponseEntity.ok(ApiResponse.success(lawyer));
    }

    /**
     * The signed-in applicant's own application, so the status stays reachable
     * after submitting rather than only existing in the moment of applying.
     */
    @GetMapping("/lawyer-applications/my")
    public ResponseEntity<ApiResponse<Lawyer>> getMyApplication(
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {

        Lawyer application = lawyerService.getApplicationByEmail(principal.getEmail());
        if (application == null) {
            return ResponseEntity.status(404)
                    .body(ApiResponse.error("No advocate application found for this account"));
        }
        return ResponseEntity.ok(ApiResponse.success(application));
    }

    /**
     * Lets an advocate set their own chat/call charges (or an admin adjust them).
     * `freeFirstConsultation` advertises a free first consultation; the rates
     * themselves are the advocate's own figure and are not capped by the app.
     */
    @PutMapping("/advocates/{id}/rates")
    public ResponseEntity<ApiResponse<Lawyer>> updateRates(
            @PathVariable String id,
            @RequestBody Map<String, Object> body,
            @AuthenticationPrincipal FirebaseUserPrincipal principal)
            throws ExecutionException, InterruptedException {

        Lawyer lawyer = lawyerService.getLawyerById(id);
        if (lawyer == null) {
            return ResponseEntity.status(404).body(ApiResponse.error("Advocate not found"));
        }
        boolean isAdmin = principal.getToken() != null
                && Boolean.TRUE.equals(principal.getToken().getClaims().get("admin"));
        String owner = lawyer.getEmail();
        if (!isAdmin && (owner == null || !owner.equalsIgnoreCase(principal.getEmail()))) {
            return ResponseEntity.status(403)
                    .body(ApiResponse.error("Only the advocate or an admin can change these rates"));
        }

        Double chatRate = asDouble(body.get("chatRatePerMinute"));
        Double callRate = asDouble(body.get("callRatePerMinute"));
        Boolean free = asBoolean(body.get("freeFirstConsultation"));
        Boolean available = asBoolean(body.get("isAvailable"));
        if (chatRate == null && callRate == null && free == null && available == null) {
            return ResponseEntity.badRequest()
                    .body(ApiResponse.error("Nothing to update: send chatRatePerMinute, callRatePerMinute, freeFirstConsultation or isAvailable"));
        }

        Lawyer updated = lawyerService.updateRates(id, chatRate, callRate, free, available);
        return ResponseEntity.ok(ApiResponse.success("Consultation charges updated", updated));
    }

    private static Double asDouble(Object value) {
        if (value instanceof Number) {
            return ((Number) value).doubleValue();
        }
        if (value instanceof String) {
            try {
                return Double.parseDouble((String) value);
            } catch (NumberFormatException ignored) {
                return null;
            }
        }
        return null;
    }

    private static Boolean asBoolean(Object value) {
        if (value instanceof Boolean) {
            return (Boolean) value;
        }
        if (value instanceof String) {
            return Boolean.parseBoolean((String) value);
        }
        return null;
    }

    @PostMapping("/lawyer-applications")
    public ResponseEntity<ApiResponse<Lawyer>> submitLawyerApplication(
            @RequestBody LawyerApplicationRequest request) throws ExecutionException, InterruptedException {
        
        Lawyer lawyer = lawyerService.submitApplication(request);
        return ResponseEntity.status(201).body(ApiResponse.success("Application submitted successfully", lawyer));
    }
}
