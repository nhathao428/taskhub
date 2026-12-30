import 'package:flutter/material.dart';
import '../models/user.dart';
import '../services/data_source.dart';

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
    dataSource.onSessionExpired = handleUnauthorized;
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      _user = await dataSource.restoreSession();
    } on Exception catch (_) {
      // Không đọc lại được phiên (vd mất mạng ở chế độ Firebase): coi như chưa
      // đăng nhập, người dùng vẫn vào được màn đăng nhập.
    }
    if (_user != null) notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _loading = true;
    _error = null;
    _sessionExpired = false;
    notifyListeners();
    try {
      _user = await dataSource.login(email, password);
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
      await dataSource.register(username, email, password);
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
    await dataSource.logout();
  }

  /// Màn đăng nhập gọi sau khi đã hiển thị thông báo "phiên hết hạn".
  void acknowledgeSessionExpired() {
    if (!_sessionExpired) return;
    _sessionExpired = false;
    notifyListeners();
  }
}
