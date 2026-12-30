package com.example.taskmanagement;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

import java.time.ZoneId;
import java.util.TimeZone;

/**
 * @EnableScheduling: bật cho FaceCaptureCleanupJob — tự xoá ảnh check-in nghi vấn quá hạn
 * lưu trữ (dữ liệu sinh trắc học không giữ vô thời hạn).
 */
@SpringBootApplication
@EnableScheduling
public class TaskManagementApplication {
    static final String DEFAULT_TIME_ZONE = "Asia/Ho_Chi_Minh";

    public static void main(String[] args) {
        applyTimeZone(System.getenv("APP_TIMEZONE"));
        SpringApplication.run(TaskManagementApplication.class, args);
    }

    /**
     * Giờ chấm công lấy từ LocalTime.now(), tức theo múi giờ của máy chủ. Container Docker và
     * Render chạy UTC nên giờ lưu bị chậm 7 tiếng so với giờ Việt Nam.
     */
    static void applyTimeZone(String configured) {
        String id = configured == null || configured.isBlank() ? DEFAULT_TIME_ZONE : configured.trim();
        TimeZone.setDefault(TimeZone.getTimeZone(ZoneId.of(id)));
    }
}
