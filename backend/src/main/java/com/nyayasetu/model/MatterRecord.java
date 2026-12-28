package com.nyayasetu.model;

import java.util.Map;

public class MatterRecord {
    private String id;
    private String matterId;
    private String author;
    private String kind; // note, task, advice, document_request, timeline
    private String title;
    private String body;
    private Long dueAt;
    private Long completedAt;
    private Long createdAt;

    public MatterRecord() {}

    public MatterRecord(Map<String, Object> map) {
        this.id = (String) map.get("id");
        this.matterId = (String) map.get("matterId");
        this.author = (String) map.get("author");
        this.kind = (String) map.get("kind");
        this.title = (String) map.get("title");
        this.body = (String) map.get("body");
        this.dueAt = map.get("dueAt") instanceof Number ? ((Number) map.get("dueAt")).longValue() : null;
        this.completedAt = map.get("completedAt") instanceof Number ? ((Number) map.get("completedAt")).longValue() : null;
        this.createdAt = map.get("createdAt") instanceof Number ? ((Number) map.get("createdAt")).longValue() : null;
    }

    public Map<String, Object> toMap() {
        // Map.entry throws on a null value, which is what turned a record
        // posted with type/description into a 500. Every field is defaulted
        // here, the same way id and title already were.
        return Map.ofEntries(
            Map.entry("id", id != null ? id : ""),
            Map.entry("matterId", matterId != null ? matterId : ""),
            Map.entry("author", author != null ? author : ""),
            Map.entry("kind", kind != null ? kind : ""),
            Map.entry("title", title != null ? title : ""),
            Map.entry("body", body != null ? body : ""),
            Map.entry("dueAt", dueAt != null ? dueAt : 0L),
            Map.entry("completedAt", completedAt != null ? completedAt : 0L),
            Map.entry("createdAt", createdAt != null ? createdAt : 0L)
        );
    }

    // Getters and setters
    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getMatterId() { return matterId; }
    public void setMatterId(String matterId) { this.matterId = matterId; }
    public String getAuthor() { return author; }
    public void setAuthor(String author) { this.author = author; }
    public String getKind() { return kind; }
    public void setKind(String kind) { this.kind = kind; }
    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }
    public String getBody() { return body; }
    public void setBody(String body) { this.body = body; }
    // Defect 1062: the client names these type/description while the
    // document stores kind/body. Both spellings read and write the same
    // value, so a payload in either shape lands in the same document and
    // the response carries both names.
    public String getType() { return kind; }
    public void setType(String type) { this.kind = type; }
    public String getDescription() { return body; }
    public void setDescription(String description) { this.body = description; }
    public Long getDueAt() { return dueAt; }
    public void setDueAt(Long dueAt) { this.dueAt = dueAt; }
    public Long getCompletedAt() { return completedAt; }
    public void setCompletedAt(Long completedAt) { this.completedAt = completedAt; }
    public Long getCreatedAt() { return createdAt; }
    public void setCreatedAt(Long createdAt) { this.createdAt = createdAt; }
}
