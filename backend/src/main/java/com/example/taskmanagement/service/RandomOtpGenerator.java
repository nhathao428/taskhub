package com.example.taskmanagement.service;

import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

import java.security.SecureRandom;

/**
 * OTP ngẫu nhiên 6 chữ số — hành vi mặc định cho mọi profile KHÁC {@code dev}.
 *
 * Mã KHÔNG bao giờ được ghi ra log.
 */
@Component
@Profile("!dev")
public class RandomOtpGenerator implements OtpGenerator {

    private static final SecureRandom RANDOM = new SecureRandom();
    private static final int OTP_BOUND = 1_000_000;

    @Override
    public String generate() {
        return String.format("%06d", RANDOM.nextInt(OTP_BOUND));
    }
}
