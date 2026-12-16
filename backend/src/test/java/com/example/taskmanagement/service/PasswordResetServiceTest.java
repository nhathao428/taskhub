package com.example.taskmanagement.service;

import com.example.taskmanagement.dto.ForgotPasswordRequest;
import com.example.taskmanagement.dto.ResetPasswordRequest;
import com.example.taskmanagement.entity.PasswordResetOtp;
import com.example.taskmanagement.entity.User;
import com.example.taskmanagement.exception.BusinessException;
import com.example.taskmanagement.mail.OtpMailSender;
import com.example.taskmanagement.repository.PasswordResetOtpRepository;
import com.example.taskmanagement.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

import java.time.LocalDateTime;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PasswordResetServiceTest {

    private static final String EMAIL = "hao@example.com";
    private static final String OTP = "123456";

    @Mock
    private UserRepository userRepository;

    @Mock
    private PasswordResetOtpRepository otpRepository;

    @Mock
    private OtpGenerator otpGenerator;

    @Mock
    private OtpMailSender mailSender;

    // Encoder thật (strength thấp cho test nhanh) để kiểm tra OTP được hash chứ
    // không lưu mã gốc.
    private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder(4);

    private PasswordResetService service;

    @BeforeEach
    void setUp() {
        service = new PasswordResetService(
                userRepository, otpRepository, passwordEncoder, otpGenerator, mailSender);
        ReflectionTestUtils.setField(service, "otpTtlMinutes", 10L);
    }

    private User existingUser() {
        User user = new User();
        user.setUserId(1L);
        user.setUsername("hao");
        user.setEmail(EMAIL);
        user.setPassword(passwordEncoder.encode("MatKhauCu@1"));
        user.setRole("EMPLOYEE");
        return user;
    }

    private PasswordResetOtp validOtpRecord() {
        PasswordResetOtp record = new PasswordResetOtp();
        record.setId(10L);
        record.setEmail(EMAIL);
        record.setOtpHash(passwordEncoder.encode(OTP));
        record.setExpiresAt(LocalDateTime.now().plusMinutes(10));
        record.setCreatedAt(LocalDateTime.now());
        return record;
    }

    // ─── requestOtp ──────────────────────────────────────────────────────────

    @Test
    @DisplayName("requestOtp: email không tồn tại thì không gửi mail, không lưu OTP")
    void requestOtp_unknownEmail_doesNothing() {
        when(userRepository.findByEmail("khongcoai@example.com")).thenReturn(Optional.empty());
        ForgotPasswordRequest request = new ForgotPasswordRequest();
        request.setEmail("khongcoai@example.com");

        service.requestOtp(request);

        verify(mailSender, never()).sendOtp(anyString(), anyString());
        verify(otpRepository, never()).save(any());
    }

    @Test
    @DisplayName("requestOtp: email tồn tại thì lưu OTP đã hash và gửi mail")
    void requestOtp_knownEmail_savesHashedOtpAndSendsMail() {
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(existingUser()));
        when(otpGenerator.generate()).thenReturn(OTP);
        ForgotPasswordRequest request = new ForgotPasswordRequest();
        request.setEmail(EMAIL);

        service.requestOtp(request);

        ArgumentCaptor<PasswordResetOtp> saved = ArgumentCaptor.forClass(PasswordResetOtp.class);
        verify(otpRepository).save(saved.capture());
        PasswordResetOtp record = saved.getValue();

        assertEquals(EMAIL, record.getEmail());
        assertNotEquals(OTP, record.getOtpHash(), "OTP phải được hash, không lưu mã gốc");
        assertTrue(passwordEncoder.matches(OTP, record.getOtpHash()));
        assertFalse(record.isUsed());
        assertEquals(0, record.getAttempts());
        assertTrue(record.getExpiresAt().isAfter(LocalDateTime.now()));

        verify(mailSender).sendOtp(EMAIL, OTP);
    }

    @Test
    @DisplayName("requestOtp: xin mã mới thì vô hiệu hoá mọi mã cũ")
    void requestOtp_invalidatesPreviousCodes() {
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(existingUser()));
        when(otpGenerator.generate()).thenReturn(OTP);
        ForgotPasswordRequest request = new ForgotPasswordRequest();
        request.setEmail(EMAIL);

        service.requestOtp(request);

        verify(otpRepository).invalidateAllForEmail(EMAIL);
    }

    @Test
    @DisplayName("requestOtp: email thừa khoảng trắng vẫn tra cứu đúng")
    void requestOtp_trimsEmail() {
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(existingUser()));
        when(otpGenerator.generate()).thenReturn(OTP);
        ForgotPasswordRequest request = new ForgotPasswordRequest();
        request.setEmail("  " + EMAIL + "  ");

        service.requestOtp(request);

        verify(userRepository).findByEmail(EMAIL);
    }

    // ─── resetPassword ───────────────────────────────────────────────────────

    @Test
    @DisplayName("resetPassword: OTP đúng thì đổi mật khẩu và đánh dấu mã đã dùng")
    void resetPassword_validOtp_updatesPasswordAndConsumesOtp() {
        PasswordResetOtp record = validOtpRecord();
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.of(record));
        User user = existingUser();
        String oldHash = user.getPassword();
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(user));

        service.resetPassword(resetRequest(OTP, "MatKhauMoi@1"));

        assertNotEquals(oldHash, user.getPassword(), "mật khẩu phải được đổi");
        assertTrue(passwordEncoder.matches("MatKhauMoi@1", user.getPassword()));
        assertTrue(record.isUsed(), "OTP phải bị đánh dấu đã dùng");
        verify(userRepository).save(user);
    }

    @Test
    @DisplayName("resetPassword: không có OTP nào thì báo lỗi")
    void resetPassword_noOtp_throws() {
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.empty());

        BusinessException ex = assertThrows(BusinessException.class,
                () -> service.resetPassword(resetRequest(OTP, "MatKhauMoi@1")));

        assertTrue(ex.getMessage().contains("không hợp lệ") || ex.getMessage().contains("hết hạn"));
        verify(userRepository, never()).save(any());
    }

    @Test
    @DisplayName("resetPassword: OTP sai thì tăng số lần thử và không đổi mật khẩu")
    void resetPassword_wrongOtp_incrementsAttempts() {
        PasswordResetOtp record = validOtpRecord();
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.of(record));

        assertThrows(BusinessException.class,
                () -> service.resetPassword(resetRequest("999999", "MatKhauMoi@1")));

        assertEquals(1, record.getAttempts());
        assertFalse(record.isUsed(), "mã sai một lần thì vẫn còn dùng được");
        verify(userRepository, never()).save(any());
    }

    @Test
    @DisplayName("resetPassword: OTP hết hạn thì báo lỗi và huỷ mã")
    void resetPassword_expiredOtp_throwsAndConsumes() {
        PasswordResetOtp record = validOtpRecord();
        record.setExpiresAt(LocalDateTime.now().minusMinutes(1));
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.of(record));

        BusinessException ex = assertThrows(BusinessException.class,
                () -> service.resetPassword(resetRequest(OTP, "MatKhauMoi@1")));

        assertTrue(ex.getMessage().contains("hết hạn"));
        assertTrue(record.isUsed());
        verify(userRepository, never()).save(any());
    }

    @Test
    @DisplayName("resetPassword: quá số lần thử thì huỷ mã, kể cả khi nhập đúng")
    void resetPassword_tooManyAttempts_throws() {
        PasswordResetOtp record = validOtpRecord();
        record.setAttempts(5);
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.of(record));

        BusinessException ex = assertThrows(BusinessException.class,
                () -> service.resetPassword(resetRequest(OTP, "MatKhauMoi@1")));

        assertTrue(ex.getMessage().contains("quá nhiều lần"));
        assertTrue(record.isUsed());
        verify(userRepository, never()).save(any());
    }

    @Test
    @DisplayName("resetPassword: OTP không dùng lại được lần thứ hai")
    void resetPassword_otpIsSingleUse() {
        PasswordResetOtp record = validOtpRecord();
        when(otpRepository.findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(EMAIL))
                .thenReturn(Optional.of(record))   // lần 1: còn dùng được
                .thenReturn(Optional.empty());      // lần 2: đã used -> query không trả nữa
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(existingUser()));

        service.resetPassword(resetRequest(OTP, "MatKhauMoi@1"));

        assertThrows(BusinessException.class,
                () -> service.resetPassword(resetRequest(OTP, "MatKhauKhac@2")));
    }

    private ResetPasswordRequest resetRequest(String otp, String newPassword) {
        ResetPasswordRequest request = new ResetPasswordRequest();
        request.setEmail(EMAIL);
        request.setOtp(otp);
        request.setNewPassword(newPassword);
        return request;
    }
}
