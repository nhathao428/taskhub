import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/employee.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../models/attendance.dart';
import '../models/employee_suggestion.dart';
import '../models/office_location.dart';

class ApiService {
  static const String _baseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:5000');
  static const String _tokenKey = 'jwt_token';

  // ─── Token management ───────────────────────────────────────────────────────

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  /// Mọi khoá SharedPreferences gắn với tài khoản đang đăng nhập.
  static const List<String> sessionKeys = <String>[
    _tokenKey,
    'username',
    'email',
    'role',
  ];

  /// Xoá token + toàn bộ dữ liệu tài khoản cũ khỏi máy.
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in sessionKeys) {
      await prefs.remove(key);
    }
  }

  /// Gọi khi một request CẦN xác thực bị backend trả 401 (token hết hạn hoặc
  /// bị thu hồi). AuthProvider đăng ký để tự đăng xuất.
  static void Function()? onUnauthorized;

  // ─── HTTP helpers ────────────────────────────────────────────────────────────

  /// Client chung: có timeout và đổi lỗi mạng thành thông báo dễ hiểu,
  /// không lộ chi tiết kỹ thuật (địa chỉ server, errno...) ra UI.
  static http.Client _http = _SafeClient(http.Client());

  /// Cho test thay client thật bằng MockClient (vẫn bọc trong _SafeClient).
  @visibleForTesting
  static set client(http.Client inner) => _http = _SafeClient(inner);

  @visibleForTesting
  static void resetClient() => _http = _SafeClient(http.Client());

  static Future<Map<String, String>> _authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// [requiresAuth] = false cho login/register: ở đó 401 nghĩa là sai mật
  /// khẩu, KHÔNG phải phiên hết hạn.
  static dynamic _unwrap(http.Response response, {bool requiresAuth = true}) {
    // Kiểm tra 401 TRƯỚC khi decode: body 401 có thể rỗng.
    if (requiresAuth && response.statusCode == 401) {
      onUnauthorized?.call();
      throw ApiException(
          'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.', 401);
    }
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException('Máy chủ phản hồi không hợp lệ (mã ${response.statusCode})',
          response.statusCode);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body is Map<String, dynamic>) {
        return body['data'] ?? body;
      }
      return body;
    }
    final errorMsg = (body is Map<String, dynamic>)
        ? (body['error'] ?? body['message'] ?? 'Lỗi không xác định')
        : 'Lỗi ${response.statusCode}';
    throw ApiException(errorMsg.toString(), response.statusCode);
  }

  // ─── Auth ────────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    // Backend trả 401 kèm message tiếng Anh ("Authentication failed") cho mọi
    // lỗi xác thực. Ở màn đăng nhập, 401 chỉ có nghĩa là sai email/mật khẩu,
    // nên đổi sang thông báo tiếng Việt thay vì hiện nguyên văn của server.
    if (response.statusCode == 401) {
      throw ApiException('Email hoặc mật khẩu không đúng.', 401);
    }
    return _unwrap(response, requiresAuth: false) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> register(
      String username, String email, String password) async {
    // v2: yêu cầu mật khẩu có chữ + số + ký tự đặc biệt (validate phía client trong register_screen.dart).
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/v2/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'email': email, 'password': password}),
    );
    return _unwrap(response, requiresAuth: false) as Map<String, dynamic>;
  }

  // ─── Employees ───────────────────────────────────────────────────────────────

  static Future<List<Employee>> getEmployees() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/employees'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Employee.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Employee> createEmployee(Map<String, dynamic> body) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/employees'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Employee.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Returns the Employee profile of the currently authenticated user.
  static Future<Employee> getMyProfile() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/employees/me'),
      headers: await _authHeaders(),
    );
    return Employee.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  // ─── Projects ────────────────────────────────────────────────────────────────

  static Future<List<Project>> getProjects() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/projects'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Project.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Project> createProject(Map<String, dynamic> body) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/projects'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Project.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  // ─── Tasks ───────────────────────────────────────────────────────────────────

  static Future<List<Task>> getTasks() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/tasks'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Task.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Returns tasks assigned to the currently authenticated employee.
  static Future<List<Task>> getMyTasks() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/tasks/me'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Task.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Task> createTask(Map<String, dynamic> body) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/tasks'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Task.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Manager-level: full task update (PUT).
  static Future<Task> updateTask(int taskId, Map<String, dynamic> body) async {
    final response = await _http.put(
      Uri.parse('$_baseUrl/api/tasks/$taskId'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Task.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Self-service: update status of a task assigned to the current employee (PATCH).
  static Future<Task> updateMyTaskStatus(int taskId, String status) async {
    final response = await _http.patch(
      Uri.parse('$_baseUrl/api/tasks/$taskId/status'),
      headers: await _authHeaders(),
      body: jsonEncode({'status': status}),
    );
    return Task.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  // ─── Attendance ──────────────────────────────────────────────────────────────

  static Future<List<Attendance>> getAttendance() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/attendance'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Attendance.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Returns attendance history for the currently authenticated employee.
  static Future<List<Attendance>> getMyAttendance() async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/attendance/me'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => Attendance.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Self check-in (employeeId resolved from JWT) – có gửi kèm vị trí GPS.
  static Future<Attendance> checkInSelf({
    double? latitude,
    double? longitude,
    bool? isMocked,
  }) async {
    final body = <String, dynamic>{};
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (isMocked != null) body['isMocked'] = isMocked;
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/attendance/me/checkin'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Attendance.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Self check-out (closes today's open attendance for current employee).
  static Future<Attendance> checkOutSelf({
    double? latitude,
    double? longitude,
    bool? isMocked,
  }) async {
    final body = <String, dynamic>{};
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (isMocked != null) body['isMocked'] = isMocked;
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/attendance/me/checkout'),
      headers: await _authHeaders(),
      body: jsonEncode(body),
    );
    return Attendance.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Lấy danh sách văn phòng (offices) – cần để hiển thị bản đồ & geofence.
  static Future<List<OfficeLocation>> getOfficeLocations({bool activeOnly = true}) async {
    final response = await _http.get(
      Uri.parse('$_baseUrl/api/office-locations?activeOnly=$activeOnly'),
      headers: await _authHeaders(),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data.map((e) => OfficeLocation.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Manager-level: check in for an arbitrary employee.
  static Future<Attendance> checkIn(int employeeId) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/attendance/checkin'),
      headers: await _authHeaders(),
      body: jsonEncode({'employeeId': employeeId}),
    );
    return Attendance.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  /// Manager-level: close a specific attendance record.
  static Future<Attendance> checkOut(int attendanceId) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/attendance/checkout'),
      headers: await _authHeaders(),
      body: jsonEncode({'attendanceId': attendanceId}),
    );
    return Attendance.fromJson(_unwrap(response) as Map<String, dynamic>);
  }

  // ─── AI Suggestions ──────────────────────────────────────────────────────────

  static Future<List<EmployeeSuggestion>> recommendEmployees({
    required String taskTitle,
    String? taskDescription,
  }) async {
    final response = await _http.post(
      Uri.parse('$_baseUrl/api/suggestions/recommend'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'taskTitle': taskTitle,
        if (taskDescription != null) 'taskDescription': taskDescription,
      }),
    );
    final data = _unwrap(response) as List<dynamic>;
    return data
        .map((e) => EmployeeSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;

  ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

class _SafeClient extends http.BaseClient {
  static const _timeout = Duration(seconds: 15);
  final http.Client _inner;

  _SafeClient(this._inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    try {
      return await _inner.send(request).timeout(_timeout);
    } on TimeoutException {
      throw ApiException('Máy chủ không phản hồi, vui lòng thử lại sau', 0);
    } on http.ClientException {
      throw ApiException('Không kết nối được máy chủ, kiểm tra mạng và thử lại', 0);
    }
  }
}
