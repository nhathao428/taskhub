package com.example.taskmanagement.repository;

import com.example.taskmanagement.entity.PasswordResetOtp;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Optional;

public interface PasswordResetOtpRepository extends JpaRepository<PasswordResetOtp, Long> {

    /** OTP còn hiệu lực mới nhất của một email. */
    Optional<PasswordResetOtp> findFirstByEmailAndUsedFalseOrderByCreatedAtDesc(String email);

    /** Vô hiệu hoá mọi OTP cũ khi người dùng xin mã mới. */
    @Modifying
    @Query("update PasswordResetOtp o set o.used = true where o.email = :email and o.used = false")
    int invalidateAllForEmail(@Param("email") String email);
}
