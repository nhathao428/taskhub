package com.example.taskmanagement;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.LocalTime;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.TimeZone;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;

class ApplicationTimeZoneTest {

    private final TimeZone original = TimeZone.getDefault();

    @BeforeEach
    void serverRunsInUtc() {
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
    }

    @AfterEach
    void restore() {
        TimeZone.setDefault(original);
    }

    @Test
    @DisplayName("máy chủ UTC: mặc định vẫn lấy giờ Việt Nam")
    void defaultsToVietnamTime() {
        TaskManagementApplication.applyTimeZone(null);
        assertThat(ZoneId.systemDefault()).isEqualTo(ZoneId.of("Asia/Ho_Chi_Minh"));
        assertThat(LocalTime.now())
                .isCloseTo(LocalTime.now(ZoneId.of("Asia/Ho_Chi_Minh")), within(5, ChronoUnit.SECONDS));
    }

    @Test
    @DisplayName("APP_TIMEZONE đổi được múi giờ")
    void canBeOverridden() {
        TaskManagementApplication.applyTimeZone("Asia/Tokyo");
        assertThat(ZoneId.systemDefault()).isEqualTo(ZoneId.of("Asia/Tokyo"));
    }
}
