package com.example.taskmanagement.dto;

import com.fasterxml.jackson.annotation.JsonIgnore;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.time.LocalDate;

@Data
public class UpdateTaskRequest {

    @Size(max = 100, message = "Title must not exceed 100 characters")
    private String title;

    private String description;

    private String requiredSkills;

    private LocalDate dueDate;

    @Pattern(regexp = "(?i)pending|in_progress|completed",
             message = "status must be one of: pending, in_progress, completed")
    private String status;

    private Long projectId;

    private Long assignedToId;

    /** Phân biệt "gửi null" (bỏ giao việc) với "không gửi field này" (giữ người đang được giao). */
    @JsonIgnore
    private boolean assigneeProvided;

    public void setAssignedToId(Long assignedToId) {
        this.assignedToId = assignedToId;
        this.assigneeProvided = true;
    }
}
