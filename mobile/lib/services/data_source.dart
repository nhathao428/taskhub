import 'dart:typed_data';

import '../config/app_config.dart';
import '../models/attendance.dart';
import '../models/check_in_photo.dart';
import '../models/employee.dart';
import '../models/employee_suggestion.dart';
import '../models/office_location.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../models/user.dart';
import 'chat_service.dart';
import 'firebase/firebase_chat_service.dart';
import 'firebase/firebase_data_source.dart';
import 'firebase/firebase_setup.dart';
import 'rest_data_source.dart';

/// Nơi app lấy dữ liệu. Màn hình và provider chỉ biết lớp này, không biết phía
/// sau là REST hay Firebase.
///
/// Danh sách trả về dạng [Stream]: bản REST phát đúng một lần rồi đóng, bản
/// Firestore phát lại mỗi khi dữ liệu trên server đổi (real-time).
///
/// Mọi lỗi đều là `ApiException` với thông báo hiển thị thẳng cho người dùng.
abstract class DataSource {
  /// Stream còn mở sau lần phát đầu và tự nhận thay đổi từ server.
  bool get isRealtime;

  /// Người đang đăng nhập được giao việc và duyệt chấm công ngay trong app. Chế
  /// độ REST làm hai việc này trên web.
  bool get canManageTeam;
  int? get myEmployeeId;

  /// Nhân viên đổi trạng thái công việc là GỬI YÊU CẦU, quản lý duyệt mới có
  /// hiệu lực. Chế độ REST chưa có: backend đổi thẳng trạng thái.
  bool get asksTaskStatusApproval;

  /// Check-in phải qua bước chụp mặt. Chế độ REST không có: backend nhận ảnh là
  /// chạy so khớp tự động, và quản lý xem ảnh trên web.
  bool get asksCheckInPhoto;

  /// Phiên còn lưu từ lần mở app trước, hoặc null.
  Future<User?> restoreSession();
  Future<User> login(String email, String password);

  /// Tạo tài khoản EMPLOYEE. Không đăng nhập luôn: màn đăng ký đưa người dùng
  /// về màn đăng nhập.
  Future<void> register(String username, String email, String password);
  Future<void> logout();

  /// Gọi khi phiên bị kết thúc từ phía server (hết hạn, bị thu hồi).
  set onSessionExpired(void Function()? handler);

  Stream<List<Employee>> watchEmployees();
  Stream<List<Project>> watchProjects();
  Stream<List<Task>> watchTasks();
  Stream<List<Task>> watchMyTasks();
  Stream<List<Attendance>> watchAttendance();
  Stream<List<Attendance>> watchMyAttendance();
  Future<List<OfficeLocation>> getOfficeLocations();

  Future<Employee> createEmployee(Map<String, dynamic> body);

  /// Nhóm quyết định nhân viên thấy dự án nào. Chuỗi rỗng là bỏ khỏi nhóm.
  Future<Employee> setEmployeeGroup(int employeeId, String group);
  Future<Project> createProject(Map<String, dynamic> body);
  Future<Task> createTask(Map<String, dynamic> body);
  Future<Task> updateTask(int taskId, Map<String, dynamic> body);

  /// Nhân viên xin đổi trạng thái công việc của mình. Khi
  /// [asksTaskStatusApproval] bật, đây chỉ là yêu cầu chờ duyệt.
  Future<Task> updateMyTaskStatus(int taskId, String status);

  /// Quản lý duyệt (hoặc từ chối) yêu cầu đổi trạng thái của nhân viên.
  Future<Task> reviewTaskStatus(int taskId, {required bool approve});

  Future<Attendance> checkInSelf(
      {double? latitude,
      double? longitude,
      bool? isMocked,
      CheckInPhoto? photo});
  Future<Attendance> checkOutSelf(
      {double? latitude, double? longitude, bool? isMocked});
  Future<void> reviewAttendance(int attendanceId, {required bool approve});
  Future<Uint8List> getCheckInPhoto(int attendanceId);

  Future<List<EmployeeSuggestion>> recommendEmployees(
      {required String taskTitle, String? taskDescription});
}

/// Nguồn dữ liệu đang dùng. Mặc định là REST để test và bản build cũ không phải
/// cấu hình gì.
DataSource dataSource = RestDataSource();

Future<void> initDataSource() async {
  if (!AppConfig.useFirebase) return;
  await initFirebase();
  dataSource = FirebaseDataSource();
  chatService = FirebaseChatService();
}
