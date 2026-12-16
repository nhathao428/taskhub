package com.example.taskmanagement.service;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.HashSet;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.*;

class OtpGeneratorTest {

    @Test
    @DisplayName("FixedOtpGenerator: luôn trả đúng mã cố định đã cấu hình")
    void fixedGenerator_returnsConfiguredOtp() {
        OtpGenerator generator = new FixedOtpGenerator("123456");

        assertEquals("123456", generator.generate());
        assertEquals("123456", generator.generate(), "gọi nhiều lần vẫn ra cùng mã");
    }

    @Test
    @DisplayName("FixedOtpGenerator: mã cố định có thể đổi qua cấu hình")
    void fixedGenerator_respectsOverride() {
        assertEquals("000000", new FixedOtpGenerator("000000").generate());
    }

    @Test
    @DisplayName("RandomOtpGenerator: luôn là 6 chữ số")
    void randomGenerator_isSixDigits() {
        OtpGenerator generator = new RandomOtpGenerator();

        for (int i = 0; i < 200; i++) {
            String otp = generator.generate();
            assertEquals(6, otp.length(), "OTP phải đúng 6 ký tự: " + otp);
            assertTrue(otp.matches("\\d{6}"), "OTP phải toàn chữ số: " + otp);
        }
    }

    @Test
    @DisplayName("RandomOtpGenerator: không phải mã cố định, có tính ngẫu nhiên")
    void randomGenerator_isNotFixed() {
        OtpGenerator generator = new RandomOtpGenerator();
        Set<String> seen = new HashSet<>();

        for (int i = 0; i < 100; i++) {
            seen.add(generator.generate());
        }

        assertTrue(seen.size() > 50,
                "100 lần sinh phải ra nhiều giá trị khác nhau, thực tế: " + seen.size());
        assertNotEquals(Set.of("123456"), seen, "profile khác dev KHÔNG được dùng mã cố định");
    }
}
