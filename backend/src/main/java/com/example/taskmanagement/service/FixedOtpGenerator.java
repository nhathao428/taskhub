package com.example.taskmanagement.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

/**
 * OTP cố định cho môi trường dev/sandbox, mặc định {@code 123456}, và in ra log
 * để lập trình viên không phải mở hộp thư.
 *
 * CHỈ nạp ở profile {@code dev}. Profile khác dùng {@link RandomOtpGenerator}.
 */
@Component
@Profile("dev")
public class FixedOtpGenerator implements OtpGenerator {

    private static final Logger log = LoggerFactory.getLogger(FixedOtpGenerator.class);

    private final String fixedOtp;

    public FixedOtpGenerator(@Value("${app.password-reset.dev-otp:123456}") String fixedOtp) {
        this.fixedOtp = fixedOtp;
    }

    @Override
    public String generate() {
        log.warn("[DEV] OTP co dinh dang duoc su dung: {} — TUYET DOI khong dung profile dev o moi truong that.",
                fixedOtp);
        return fixedOtp;
    }
}
