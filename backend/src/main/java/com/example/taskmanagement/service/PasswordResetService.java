package com.example.taskmanagement.service;

import com.example.taskmanagement.dto.ForgotPasswordRequest;
import com.example.taskmanagement.dto.ResetPasswordRequest;
import com.example.taskmanagement.entity.PasswordResetOtp;
import com.example.taskmanagement.entity.User;
import com.example.taskmanagement.exception.BusinessException;
import com.example.taskmanagement.mail.OtpMailSender;
import com.example.taskmanagement.repository.PasswordResetOtpRepository;
import com.example.taskmanagement.repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.cache.annotation.CacheEvict;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.Optional;

/**
 * Luồng "quên mật khẩu" bằng OTP gửi qua email.
 *
 * Hành vi phụ thuộc profile thông qua hai bean được inject:
 * <ul>
 *   <li>{@link OtpGenerator} — dev: cố định 123456 + in log; khác: ngẫu nhiên SecureRandom</li>
 *   <li>{@link OtpMailSender} — dev: SMTP vào Mailpit; khác: Resend HTTP API</li>
 * </ul>
 * Bản thân service này không biết đang chạy profile nào.
 */
@Service
public class PasswordResetService {

    private static final Logger log = LoggerFactory.getLogger(PasswordResetService.class);

    /** Nhập sai quá số lần này thì mã bị huỷ — chặn brute-force 6 chữ số. */
    private static final int MAX_ATTEMPTS = 5;

    private final UserRepository userRepository;
    private final PasswordResetOtpRepository otpRepository;
    private final PasswordEncoder passwordEncoder;
    private final OtpGenerator otpGenerator;
    private final OtpMailSender mailSender;

    @Value("${app.auth.otp-ttl-minutes:10}")
    private long otpTtlMinutes;

    public PasswordResetService(UserRepository userRepository,
                                PasswordResetOtpRepository otpRepository,
                                PasswordEncoder passwordEncoder,
                                OtpGenerator otpGenerator,
                                OtpMailSender mailSender) {
        this.userRepository = userRepository;
        this.otpRepository = otpRepository;
        this.passwordEncoder = passwordEncoder;
        this.otpGenerator = otpGenerator;
        this.mailSender = mailSender;
    }

    /**
     * Sinh OTP và gửi email.
     *
     * Anti-enumeration: dù email có tồn tại hay không, controller luôn trả cùng một
     * thông điệp. Email lạ thì lặng lẽ bỏ qua, không gửi gì cả.
     */
    @Transactional
    public void requestOtp(ForgotPasswordRequest request) {
        String email = normalize(request.getEmail());
        Optional<User> maybeUser = userRepository.findByEmail(email);
        if (maybeUser.isEmpty()) {
            log.info("Yêu cầu đặt lại mật khẩu cho email không tồn tại — bỏ qua (trả về generic response).");
            return;
        }

        // Xin mã mới thì mã cũ hết hiệu lực ngay.
        otpRepository.invalidateAllForEmail(email);

        String otp = otpGenerator.generate();
        PasswordResetOtp record = new PasswordResetOtp();
        record.setEmail(email);
        record.setOtpHash(passwordEncoder.encode(otp));
        record.setExpiresAt(LocalDateTime.now().plusMinutes(otpTtlMinutes));
        otpRepository.save(record);

        mailSender.sendOtp(email, otp);
    }

    /**
     * Xác thực OTP và đặt mật khẩu mới.
     *
     * @throws BusinessException khi OTP sai, hết hạn, đã dùng, hoặc quá số lần thử
     */
    @Transactional
    @CacheEvict(value = "user_details", allEntries = true)
    public void resetPassword(ResetPasswordRequest request) {
        String email = normalize(request.getEmail());

        PasswordResetOtp record = otpRepository
                .findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(email)
                .orElseThrow(() -> new BusinessException(
                        "Mã OTP không hợp lệ hoặc đã hết hạn. Vui lòng yêu cầu mã mới."));

        if (record.isExpired(LocalDateTime.now())) {
            record.setUsed(true);
            otpRepository.save(record);
            throw new BusinessException("Mã OTP đã hết hạn. Vui lòng yêu cầu mã mới.");
        }

        if (record.getAttempts() >= MAX_ATTEMPTS) {
            record.setUsed(true);
            otpRepository.save(record);
            throw new BusinessException("Bạn đã nhập sai quá nhiều lần. Vui lòng yêu cầu mã mới.");
        }

        if (!passwordEncoder.matches(request.getOtp(), record.getOtpHash())) {
            record.setAttempts(record.getAttempts() + 1);
            otpRepository.save(record);
            log.warn("OTP đặt lại mật khẩu sai — lần thử thứ {}/{}", record.getAttempts(), MAX_ATTEMPTS);
            throw new BusinessException("Mã OTP không đúng.");
        }

        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new BusinessException("Tài khoản không tồn tại."));
        user.setPassword(passwordEncoder.encode(request.getNewPassword()));
        userRepository.save(user);

        record.setUsed(true);
        otpRepository.save(record);
        log.info("Đặt lại mật khẩu thành công cho userId={}", user.getUserId());
    }

    /**
     * Chỉ trim, KHÔNG lowercase: phần còn lại của hệ thống (login, register) lưu và
     * tra cứu email đúng như người dùng nhập, nên hạ chữ ở đây sẽ làm không tìm thấy
     * tài khoản đăng ký bằng email có chữ hoa.
     */
    private String normalize(String email) {
        return email == null ? "" : email.trim();
    }
}
