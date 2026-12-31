import 'dart:typed_data';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance.dart';
import '../models/check_in_photo.dart';
import '../models/employee.dart';
import '../models/employee_suggestion.dart';
import '../models/office_location.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../models/user.dart';
import 'api_service.dart';
import 'data_source.dart';

/// Đọc claim "role" từ payload JWT (nguồn chân lý, khớp backend). Trả [fallback]
/// nếu token sai định dạng hoặc thiếu claim (vd token cũ phát hành trước khi thêm).
String roleFromToken(String token, {String fallback = 'EMPLOYEE'}) {
  try {
    final parts = token.split('.');
    if (parts.length != 3) return fallback;
    final payload =
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    final map = jsonDecode(payload) as Map<String, dynamic>;
    final role = (map['role'] as String?)?.toUpperCase();
    return (role == null || role.isEmpty) ? fallback : role;
  } catch (_) {
    return fallback;
  }
}

/// Backend Spring Boot + PostgreSQL, dùng chung với bản web.
class RestDataSource implements DataSource {
  @override
  bool get isRealtime => false;

  @override
  bool get canManageTeam => false;

  @override
  int? get myEmployeeId => null;

  @override
  bool get asksTaskStatusApproval => false;

  @override
  bool get asksCheckInPhoto => false;

  @override
  Future<User?> restoreSession() async {
    final token = await ApiService.getToken();
    if (token == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return User(
      token: token,
      username: prefs.getString('username') ?? '',
      email: prefs.getString('email') ?? '',
      // Ưu tiên role từ chính token; fallback prefs (token cũ) rồi EMPLOYEE.
      role:
          roleFromToken(token, fallback: prefs.getString('role') ?? 'EMPLOYEE'),
    );
  }

  @override
  Future<User> login(String email, String password) async {
    final user = User.fromJson(await ApiService.login(email, password));
    await ApiService.saveToken(user.token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', user.username);
    await prefs.setString('email', user.email);
    await prefs.setString('role', user.role);
    return user;
  }

  @override
  Future<void> register(String username, String email, String password) =>
      ApiService.register(username, email, password);

  @override
  Future<void> logout() => ApiService.clearSession();

  @override
  set onSessionExpired(void Function()? handler) =>
      ApiService.onUnauthorized = handler;

  @override
  Stream<List<Employee>> watchEmployees() =>
      Stream.fromFuture(ApiService.getEmployees());

  @override
  Stream<List<Project>> watchProjects() =>
      Stream.fromFuture(ApiService.getProjects());

  @override
  Stream<List<Task>> watchTasks() => Stream.fromFuture(ApiService.getTasks());

  @override
  Stream<List<Task>> watchMyTasks() =>
      Stream.fromFuture(ApiService.getMyTasks());

  @override
  Stream<List<Attendance>> watchAttendance() =>
      Stream.fromFuture(ApiService.getAttendance());

  @override
  Stream<List<Attendance>> watchMyAttendance() =>
      Stream.fromFuture(ApiService.getMyAttendance());

  @override
  Future<List<OfficeLocation>> getOfficeLocations() =>
      ApiService.getOfficeLocations(activeOnly: true);

  @override
  Future<Employee> createEmployee(Map<String, dynamic> body) =>
      ApiService.createEmployee(body);

  @override
  Future<Employee> setEmployeeGroup(int employeeId, String group) =>
      ApiService.updateEmployee(employeeId, {'group': group});

  @override
  Future<Project> createProject(Map<String, dynamic> body) =>
      ApiService.createProject(body);

  @override
  Future<Task> createTask(Map<String, dynamic> body) =>
      ApiService.createTask(body);

  @override
  Future<Task> updateTask(int taskId, Map<String, dynamic> body) =>
      ApiService.updateTask(taskId, body);

  @override
  Future<Task> updateMyTaskStatus(int taskId, String status) =>
      ApiService.updateMyTaskStatus(taskId, status);

  @override
  Future<Task> reviewTaskStatus(int taskId, {required bool approve}) =>
      throw UnsupportedError('Chế độ REST đổi trạng thái không cần duyệt');

  @override
  Future<Attendance> checkInSelf(
          {double? latitude,
          double? longitude,
          bool? isMocked,
          CheckInPhoto? photo}) =>
      ApiService.checkInSelf(
          latitude: latitude, longitude: longitude, isMocked: isMocked);

  @override
  Future<Attendance> checkOutSelf(
          {double? latitude, double? longitude, bool? isMocked}) =>
      ApiService.checkOutSelf(
          latitude: latitude, longitude: longitude, isMocked: isMocked);

  @override
  Future<void> reviewAttendance(int attendanceId, {required bool approve}) =>
      throw UnsupportedError('Chế độ REST duyệt chấm công trên web');

  @override
  Future<Uint8List> getCheckInPhoto(int attendanceId) =>
      throw UnsupportedError('Chế độ REST xem ảnh check-in trên web');

  @override
  Future<List<EmployeeSuggestion>> recommendEmployees(
          {required String taskTitle, String? taskDescription}) =>
      ApiService.recommendEmployees(
          taskTitle: taskTitle, taskDescription: taskDescription);
}
