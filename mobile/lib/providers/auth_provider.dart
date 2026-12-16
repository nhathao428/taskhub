import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../services/api_service.dart';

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

class AuthProvider extends ChangeNotifier {
  User? _user;
  bool _loading = false;
  String? _error;
  bool _sessionExpired = false;

  User? get user => _user;
  bool get loading => _loading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  /// true khi phiên vừa bị kết thúc do token hết hạn (401) chứ không phải do
  /// người dùng bấm "Đăng xuất". Màn đăng nhập đọc cờ này để báo cho user biết.
  bool get sessionExpired => _sessionExpired;

  /// Được gọi mỗi khi phiên bị xoá (đăng xuất thủ công hoặc token hết hạn).
  /// Dùng để dọn cache dữ liệu của tài khoản cũ (xem [DataProvider.clearAll])
  /// và đưa điều hướng về gốc. Gán ở `main()`.
  void Function()? onSessionCleared;

  AuthProvider() {
    ApiService.onUnauthorized = handleUnauthorized;
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final token = await ApiService.getToken();
    if (token != null) {
      final prefs = await SharedPreferences.getInstance();
      final username = prefs.getString('username') ?? '';
      final email = prefs.getString('email') ?? '';
      // Ưu tiên role từ chính token; fallback prefs (token cũ) rồi EMPLOYEE.
      final role =
          roleFromToken(token, fallback: prefs.getString('role') ?? 'EMPLOYEE');
      _user = User(token: token, username: username, email: email, role: role);
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password) async {
    _loading = true;
    _error = null;
    _sessionExpired = false;
    notifyListeners();
    try {
      final data = await ApiService.login(email, password);
      final user = User.fromJson(data);
      await ApiService.saveToken(user.token);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('username', user.username);
      await prefs.setString('email', user.email);
      await prefs.setString('role', user.role);
      _user = user;
      return true;
    } on Exception catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> register(String username, String email, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await ApiService.register(username, email, password);
      return true;
    } on Exception catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Người dùng chủ động đăng xuất.
  Future<void> logout() async {
    _sessionExpired = false;
    await _clearSession();
  }

  /// Token hết hạn / bị thu hồi: backend trả 401 trên request cần xác thực.
  ///
  /// Idempotent — dashboard bắn song song nhiều request nên có thể nhận nhiều
  /// 401 liên tiếp, nhưng chỉ lần đầu thực sự xoá phiên.
  void handleUnauthorized() {
    if (_user == null) return;
    _sessionExpired = true;
    // Không await: 401 đến từ giữa một request khác, chỉ cần kích hoạt dọn dẹp.
    _clearSession();
  }

  /// Xoá token + mọi dữ liệu tài khoản cũ (username/email/role), rồi báo UI
  /// quay về màn đăng nhập.
  Future<void> _clearSession() async {
    _user = null;
    _error = null;
    notifyListeners();
    onSessionCleared?.call();
    await ApiService.clearSession();
  }

  /// Màn đăng nhập gọi sau khi đã hiển thị thông báo "phiên hết hạn".
  void acknowledgeSessionExpired() {
    if (!_sessionExpired) return;
    _sessionExpired = false;
    notifyListeners();
  }
}
