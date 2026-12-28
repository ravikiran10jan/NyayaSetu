package com.nyayasetu.service;

import com.nyayasetu.dto.MatterRequest;
import com.nyayasetu.model.LegalMatter;
import com.nyayasetu.model.MatterRecord;
import com.nyayasetu.repository.MatterRepository;
import com.nyayasetu.repository.MatterRecordRepository;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.concurrent.ExecutionException;

@Service
public class MatterService {

    private final MatterRepository matterRepository;
    private final MatterRecordRepository matterRecordRepository;

    public MatterService(MatterRepository matterRepository, MatterRecordRepository matterRecordRepository) {
        this.matterRepository = matterRepository;
        this.matterRecordRepository = matterRecordRepository;
    }

    /** Upper bound on a client key; longer values are truncated, not rejected. */
    private static final int MAX_IDEMPOTENCY_KEY_LENGTH = 200;

    /** Defect 1062: the record kinds the app can add. Anything else is a
     *  client bug and is rejected instead of stored. */
    private static final List<String> RECORD_KINDS =
        List.of("note", "task", "advice", "document_request", "timeline");

    /** Result of a create: {@code created} is false when a replay returned an
     *  already stored matter. */
    public record CreationResult(LegalMatter matter, boolean created) {}

    public LegalMatter createMatter(MatterRequest request, String ownerEmail, String ownerUserId) 
            throws ExecutionException, InterruptedException {
        return createMatter(request, ownerEmail, ownerUserId, null).matter();
    }

    /**
     * Creates a matter, replaying the stored row when {@code idempotencyKey}
     * was already used by this owner. Repeated taps on Create therefore yield
     * one record per intended submission rather than one per HTTP request.
     */
    public CreationResult createMatter(MatterRequest request, String ownerEmail, String ownerUserId,
            String idempotencyKey) throws ExecutionException, InterruptedException {
        
        LegalMatter matter = new LegalMatter();
        matter.setOwnerEmail(ownerEmail);
        matter.setOwnerUserId(ownerUserId);
        matter.setTitle(request.getTitle());
        matter.setPracticeArea(request.getPracticeArea());
        matter.setState(request.getState());
        matter.setLanguage(request.getLanguage());
        matter.setUrgency(request.getUrgency() != null ? request.getUrgency() : "standard");
        matter.setOpposingParty(request.getOpposingParty());
        matter.setLawyerId(request.getLawyerId());
        matter.setStatus("intake");
        matter.setConflictStatus("pending");
        matter.setCreatedAt(System.currentTimeMillis());
        matter.setUpdatedAt(System.currentTimeMillis());

        String key = idempotencyKey != null ? idempotencyKey.trim() : null;
        if (key != null && key.length() > MAX_IDEMPOTENCY_KEY_LENGTH) {
            key = key.substring(0, MAX_IDEMPOTENCY_KEY_LENGTH);
        }
        if (key == null || key.isEmpty()) {
            // No key supplied: keep the historical create-on-every-request
            // behaviour for older clients.
            return new CreationResult(matterRepository.save(matter), true);
        }

        matter.setIdempotencyKey(key);
        MatterRepository.SaveOutcome outcome = matterRepository.createIfAbsent(matter);
        return new CreationResult(outcome.matter(), outcome.created());
    }

    public List<LegalMatter> getClientMatters(String ownerUserId) throws ExecutionException, InterruptedException {
        return matterRepository.findByOwnerUserId(ownerUserId);
    }

    public LegalMatter getMatterById(String id) throws ExecutionException, InterruptedException {
        return matterRepository.findById(id);
    }

    public LegalMatter updateMatter(String id, MatterRequest request, String ownerUserId) 
            throws ExecutionException, InterruptedException {
        
        LegalMatter matter = matterRepository.findById(id);
        if (matter == null) {
            return null;
        }
        
        // Verify ownership
        if (!matter.getOwnerUserId().equals(ownerUserId)) {
            throw new SecurityException("Not authorized to update this matter");
        }

        if (request.getTitle() != null) matter.setTitle(request.getTitle());
        if (request.getPracticeArea() != null) matter.setPracticeArea(request.getPracticeArea());
        if (request.getState() != null) matter.setState(request.getState());
        if (request.getLanguage() != null) matter.setLanguage(request.getLanguage());
        if (request.getUrgency() != null) matter.setUrgency(request.getUrgency());
        if (request.getOpposingParty() != null) matter.setOpposingParty(request.getOpposingParty());
        if (request.getLawyerId() != null) matter.setLawyerId(request.getLawyerId());
        // Defect 1063: cnrNumber is written only when it was sent, and an empty
        // string clears it (never null). The client speaks a boolean hasConflict
        // while the document keeps the conflictStatus word the rest of the
        // platform reads.
        if (request.getCnrNumber() != null) {
            matter.setCnrNumber(request.getCnrNumber().trim());
        }
        if (request.getHasConflict() != null) {
            matter.setConflictStatus(
                Boolean.TRUE.equals(request.getHasConflict()) ? "conflict" : "clear");
        }

        matter.setUpdatedAt(System.currentTimeMillis());

        return matterRepository.update(matter);
    }

    public MatterRecord addMatterRecord(String matterId, MatterRecord record, String author) 
            throws ExecutionException, InterruptedException {
        
        LegalMatter matter = matterRepository.findById(matterId);
        if (matter == null) {
            throw new IllegalArgumentException("Matter not found");
        }

        // Defect 1062: type/description and kind/body now land in the same
        // fields, so this is the one place that decides what a usable
        // record is: a known kind (note by default) and a real title.
        String kind = record.getKind() != null ? record.getKind().trim().toLowerCase() : "";
        if (kind.isEmpty()) {
            kind = "note";
        } else if (!RECORD_KINDS.contains(kind)) {
            throw new IllegalArgumentException(
                "kind must be one of " + String.join(", ", RECORD_KINDS));
        }
        record.setKind(kind);

        String title = record.getTitle() != null ? record.getTitle().trim() : "";
        if (title.isEmpty()) {
            throw new IllegalArgumentException("A record needs a title");
        }
        record.setTitle(title);

        record.setMatterId(matterId);
        record.setAuthor(author);
        record.setCreatedAt(System.currentTimeMillis());

        return matterRecordRepository.save(record);
    }

    public List<MatterRecord> getMatterRecords(String matterId) throws ExecutionException, InterruptedException {
        return matterRecordRepository.findByMatterId(matterId);
    }

    public boolean isMatterOwnerOrLawyer(String matterId, String userId) throws ExecutionException, InterruptedException {
        LegalMatter matter = matterRepository.findById(matterId);
        if (matter == null) {
            return false;
        }
        // Defect 1063: a matter created without a lawyer has a null lawyerId,
        // which used to NPE here. The owner is compared first.
        if (userId != null && userId.equals(matter.getOwnerUserId())) {
            return true;
        }
        String lawyerId = matter.getLawyerId();
        return lawyerId != null && !lawyerId.isEmpty() && lawyerId.equals(userId);
    }
}
