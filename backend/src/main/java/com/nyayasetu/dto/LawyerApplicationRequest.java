package com.nyayasetu.dto;

import java.util.List;

public class LawyerApplicationRequest {
    private String name;
    private String email;
    private String barCouncil;
    private String enrolmentNumber;
    private String jurisdictionState;
    private String city;
    private List<String> practiceAreas;
    private List<String> languages;
    private Double chatRatePerMinute;
    private Double callRatePerMinute;
    private Boolean freeFirstConsultation;
    /** Declared years in practice; absent means "not specified". */
    private Integer yearsOfExperience;

    public LawyerApplicationRequest() {}

    public String getName() { return name; }
    public void setName(String name) { this.name = name; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public String getBarCouncil() { return barCouncil; }
    public void setBarCouncil(String barCouncil) { this.barCouncil = barCouncil; }
    public String getEnrolmentNumber() { return enrolmentNumber; }
    public void setEnrolmentNumber(String enrolmentNumber) { this.enrolmentNumber = enrolmentNumber; }
    public String getJurisdictionState() { return jurisdictionState; }
    public void setJurisdictionState(String jurisdictionState) { this.jurisdictionState = jurisdictionState; }
    public String getCity() { return city; }
    public void setCity(String city) { this.city = city; }
    public List<String> getPracticeAreas() { return practiceAreas; }
    public void setPracticeAreas(List<String> practiceAreas) { this.practiceAreas = practiceAreas; }
    public List<String> getLanguages() { return languages; }
    public void setLanguages(List<String> languages) { this.languages = languages; }
    public Double getChatRatePerMinute() { return chatRatePerMinute; }
    public void setChatRatePerMinute(Double chatRatePerMinute) { this.chatRatePerMinute = chatRatePerMinute; }
    public Double getCallRatePerMinute() { return callRatePerMinute; }
    public void setCallRatePerMinute(Double callRatePerMinute) { this.callRatePerMinute = callRatePerMinute; }
    public Boolean getFreeFirstConsultation() { return freeFirstConsultation; }
    public void setFreeFirstConsultation(Boolean freeFirstConsultation) { this.freeFirstConsultation = freeFirstConsultation; }
    public Integer getYearsOfExperience() { return yearsOfExperience; }
    public void setYearsOfExperience(Integer yearsOfExperience) { this.yearsOfExperience = yearsOfExperience; }
}
