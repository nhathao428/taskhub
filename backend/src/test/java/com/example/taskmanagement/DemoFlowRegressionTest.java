package com.example.taskmanagement;

import com.example.taskmanagement.config.DevTestAccountSeeder;
import com.example.taskmanagement.entity.Employee;
import com.example.taskmanagement.entity.Task;
import com.example.taskmanagement.entity.User;
import com.example.taskmanagement.repository.EmployeeRepository;
import com.example.taskmanagement.repository.TaskRepository;
import com.example.taskmanagement.repository.UserRepository;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Các luồng từng hỏng khi chạy thật ở profile dev, đi qua HTTP + security + JSON thật. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("dev")
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:demoflowtest;DB_CLOSE_DELAY=-1;DB_CLOSE_ON_EXIT=FALSE",
        "spring.datasource.driver-class-name=org.h2.Driver",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "spring.jpa.properties.hibernate.dialect=org.hibernate.dialect.H2Dialect",
        "spring.flyway.enabled=false",
        "server.port=0"
})
class DemoFlowRegressionTest {

    @Autowired private MockMvc mvc;
    @Autowired private UserRepository userRepository;
    @Autowired private EmployeeRepository employeeRepository;
    @Autowired private TaskRepository taskRepository;
    @Autowired private DevTestAccountSeeder seeder;

    private Employee seeded(String email) {
        User account = userRepository.findByEmail(email).orElseThrow();
        return employeeRepository.findByUser(account).orElseThrow();
    }

    private Task taskAssignedTo(Employee employee) {
        Task task = new Task();
        task.setTitle("Việc thử");
        task.setStatus("pending");
        task.setAssignedTo(employee);
        return taskRepository.save(task);
    }

    private void putTask(Long id, String json) throws Exception {
        mvc.perform(put("/api/tasks/" + id).with(user("dev.manager").roles("MANAGER"))
                .contentType(MediaType.APPLICATION_JSON).content(json))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("tài khoản nhân viên mẫu xem việc và chấm công được ngay")
    void seededEmployeesCanUseSelfService() throws Exception {
        for (String name : new String[] {"dev.employee", "dev.employee2"}) {
            mvc.perform(get("/api/tasks/me").with(user(name).roles("EMPLOYEE")))
                    .andExpect(status().isOk());
            mvc.perform(post("/api/attendance/me/checkin").with(user(name).roles("EMPLOYEE")))
                    .andExpect(status().isCreated());
        }
    }

    @Test
    @DisplayName("database cũ có tài khoản mẫu nhưng thiếu hồ sơ thì khởi động lại sẽ bù, không tạo trùng")
    void seederBackfillsMissingProfile() {
        User existing = userRepository.findByEmail("manager@taskhub.dev").orElseThrow();
        assertThat(employeeRepository.existsByUser(existing)).isTrue();
        employeeRepository.delete(employeeRepository.findByUser(existing).orElseThrow());

        seeder.run(null);
        seeder.run(null);

        assertThat(employeeRepository.findAll())
                .filteredOn(e -> e.getUser() != null
                        && e.getUser().getEmail().equals("manager@taskhub.dev"))
                .hasSize(1);
    }

    @Test
    @DisplayName("gửi assignedToId = null thì bỏ giao việc")
    void explicitNullUnassignsTask() throws Exception {
        Task task = taskAssignedTo(seeded("employee@taskhub.dev"));
        putTask(task.getTaskId(), "{\"title\":\"Việc thử\",\"assignedToId\":null}");
        assertThat(taskRepository.findById(task.getTaskId()).orElseThrow().getAssignedTo()).isNull();
    }

    @Test
    @DisplayName("không gửi assignedToId thì giữ người đang được giao")
    void missingFieldKeepsAssignee() throws Exception {
        Employee employee = seeded("employee@taskhub.dev");
        Task task = taskAssignedTo(employee);
        putTask(task.getTaskId(), "{\"status\":\"in_progress\"}");
        assertThat(taskRepository.findById(task.getTaskId()).orElseThrow().getAssignedTo().getEmployeeId())
                .isEqualTo(employee.getEmployeeId());
    }

    @Test
    @DisplayName("gửi id người khác thì đổi người được giao")
    void newIdReassignsTask() throws Exception {
        Task task = taskAssignedTo(seeded("employee@taskhub.dev"));
        Long other = seeded("employee2@taskhub.dev").getEmployeeId();
        putTask(task.getTaskId(), "{\"assignedToId\":" + other + "}");
        assertThat(taskRepository.findById(task.getTaskId()).orElseThrow().getAssignedTo().getEmployeeId())
                .isEqualTo(other);
    }

    @Test
    @DisplayName("nhân viên thấy dự án sau khi quản lý xếp cả hai vào cùng nhóm")
    void employeeSeesProjectOfSameGroup() throws Exception {
        Long id = seeded("employee2@taskhub.dev").getEmployeeId();
        mvc.perform(put("/api/employees/" + id).with(user("dev.manager").roles("MANAGER"))
                .contentType(MediaType.APPLICATION_JSON).content("{\"group\":\"Nhóm Demo\"}"))
                .andExpect(status().isOk());
        mvc.perform(post("/api/projects").with(user("dev.manager").roles("MANAGER"))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\":\"Dự án demo\",\"startDate\":\"2026-12-30\",\"group\":\"Nhóm Demo\"}"))
                .andExpect(status().isCreated());
        mvc.perform(get("/api/projects").with(user("dev.employee2").roles("EMPLOYEE")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data[0].name").value("Dự án demo"));
    }
}
