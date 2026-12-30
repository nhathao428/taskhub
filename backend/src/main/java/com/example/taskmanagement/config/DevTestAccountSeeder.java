package com.example.taskmanagement.config;

import com.example.taskmanagement.entity.Employee;
import com.example.taskmanagement.entity.User;
import com.example.taskmanagement.repository.EmployeeRepository;
import com.example.taskmanagement.repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.core.annotation.Order;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Optional;

/**
 * Tạo sẵn vài tài khoản test cho sandbox dev — CHỈ chạy ở profile {@code dev}.
 *
 * Mật khẩu dùng chung, cấu hình qua {@code app.dev.seed-password}
 * (mặc định {@code DevTest@123}, ghi trong README). Mật khẩu KHÔNG được in ra log.
 *
 * Vì bean có {@code @Profile("dev")}, nó không tồn tại ở prod/postgres/test —
 * không có đường nào tạo ra các tài khoản này ngoài môi trường dev.
 */
@Component
@Profile("dev")
@Order(100) // chạy sau AdminSeeder/ManagerSeeder
public class DevTestAccountSeeder implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(DevTestAccountSeeder.class);

    private final UserRepository userRepository;
    private final EmployeeRepository employeeRepository;
    private final PasswordEncoder passwordEncoder;
    private final String seedPassword;

    public DevTestAccountSeeder(UserRepository userRepository,
                                EmployeeRepository employeeRepository,
                                PasswordEncoder passwordEncoder,
                                @Value("${app.dev.seed-password:DevTest@123}") String seedPassword) {
        this.userRepository = userRepository;
        this.employeeRepository = employeeRepository;
        this.passwordEncoder = passwordEncoder;
        this.seedPassword = seedPassword;
    }

    private record SeedAccount(String username, String email, String role) {}

    private static final List<SeedAccount> ACCOUNTS = List.of(
            new SeedAccount("dev.admin", "admin@taskhub.dev", "ADMIN"),
            new SeedAccount("dev.manager", "manager@taskhub.dev", "MANAGER"),
            new SeedAccount("dev.employee", "employee@taskhub.dev", "EMPLOYEE"),
            new SeedAccount("dev.employee2", "employee2@taskhub.dev", "EMPLOYEE")
    );

    @Override
    public void run(ApplicationArguments args) {
        int created = 0;
        for (SeedAccount account : ACCOUNTS) {
            Optional<User> existing = userRepository.findByEmail(account.email())
                    .or(() -> userRepository.findByUsername(account.username()));
            if (existing.isPresent()) {
                ensureProfile(existing.get());
                continue;
            }
            User user = new User();
            user.setUsername(account.username());
            user.setEmail(account.email());
            user.setPassword(passwordEncoder.encode(seedPassword));
            user.setRole(account.role());
            userRepository.save(user);
            ensureProfile(user);
            created++;
        }

        log.warn("""
                [DEV] Tai khoan test (chi co o profile dev) — tao moi: {}
                  admin@taskhub.dev     (ADMIN)
                  manager@taskhub.dev   (MANAGER)
                  employee@taskhub.dev  (EMPLOYEE)
                  employee2@taskhub.dev (EMPLOYEE)
                  Mat khau chung: xem app.dev.seed-password / README (khong in ra log)
                  OTP quen mat khau co dinh: 123456 (app.password-reset.dev-otp)
                  Hop thu Mailpit: http://localhost:8025""", created);
    }

    /** Thiếu hồ sơ Employee thì xem việc và chấm công của chính mình đều trả 404. */
    private void ensureProfile(User user) {
        if ("ADMIN".equals(user.getRole()) || employeeRepository.existsByUser(user)) {
            return;
        }
        Employee employee = new Employee();
        employee.setUser(user);
        employee.setFirstName(user.getUsername());
        employee.setLastName("");
        employee.setGroup("Nhóm Demo");
        employeeRepository.save(employee);
    }
}
