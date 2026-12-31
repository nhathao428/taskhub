import 'dart:async';

import 'package:flutter/material.dart';
import '../models/employee.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../models/attendance.dart';
import '../models/employee_suggestion.dart';
import '../services/api_service.dart';
import '../services/data_source.dart';

class DataProvider extends ChangeNotifier {
  List<Employee> _employees = [];
  List<Project> _projects = [];
  List<Task> _tasks = [];
  List<Attendance> _attendance = [];
  List<EmployeeSuggestion> _suggestions = [];

  bool _loadingEmployees = false;
  bool _loadingProjects = false;
  bool _loadingTasks = false;
  bool _loadingAttendance = false;
  bool _loadingSuggestions = false;

  String? _employeesError;
  String? _projectsError;
  String? _tasksError;
  String? _attendanceError;
  String? _suggestionsError;

  List<Employee> get employees => _employees;
  List<Project> get projects => _projects;
  List<Task> get tasks => _tasks;
  List<Attendance> get attendance => _attendance;
  List<EmployeeSuggestion> get suggestions => _suggestions;

  bool get loadingEmployees => _loadingEmployees;
  bool get loadingProjects => _loadingProjects;
  bool get loadingTasks => _loadingTasks;
  bool get loadingAttendance => _loadingAttendance;
  bool get loadingSuggestions => _loadingSuggestions;

  String? get employeesError => _employeesError;
  String? get projectsError => _projectsError;
  String? get tasksError => _tasksError;
  String? get attendanceError => _attendanceError;
  String? get suggestionsError => _suggestionsError;

  // ─── Lắng nghe dữ liệu ───────────────────────────────────────────────────────

  final _active = <String, ({StreamSubscription<void> sub, Completer<void> first})>{};

  /// Mở stream của một danh sách, thay stream cũ cùng [key] nếu có. Future trả
  /// về xong khi có dữ liệu (hoặc lỗi) đầu tiên — đủ cho nút làm mới; ở chế độ
  /// Firebase, stream vẫn sống tiếp và cập nhật danh sách khi server đổi.
  Future<void> _listen<T>(
    String key,
    Stream<List<T>> Function() open, {
    required void Function(bool) onLoading,
    required void Function(List<T>) onData,
    required void Function(String?) onError,
  }) {
    // Lúc mở app, Tổng quan và các tab cùng xin một danh sách; mở hai stream
    // Firestore giống nhau thì tốn gấp đôi lượt đọc.
    final current = _active[key];
    if (dataSource.isRealtime &&
        current != null &&
        !current.first.isCompleted) {
      return current.first.future;
    }
    _stop(key);
    onLoading(true);
    onError(null);
    notifyListeners();

    final first = Completer<void>();
    void finish(void Function() apply) {
      apply();
      onLoading(false);
      notifyListeners();
      if (!first.isCompleted) first.complete();
    }

    final sub = open().listen(
      (list) => finish(() {
        onData(list);
        onError(null);
      }),
      onError: (Object e) => finish(() => onError(e.toString())),
    );
    _active[key] = (sub: sub, first: first);
    return first.future;
  }

  void _stop(String key) {
    final old = _active.remove(key);
    old?.sub.cancel();
    if (old != null && !old.first.isCompleted) old.first.complete();
  }

  /// Thêm bản ghi vừa tạo, trừ khi stream real-time đã đưa nó vào trước rồi.
  static List<T> _withItem<T>(List<T> list, T item, int Function(T) id) =>
      list.any((e) => id(e) == id(item)) ? list : [...list, item];

  // ─── Employees ───────────────────────────────────────────────────────────────

  Future<void> fetchEmployees() => _listen(
        'employees',
        dataSource.watchEmployees,
        onLoading: (v) => _loadingEmployees = v,
        onData: (list) => _employees = list,
        onError: (e) => _employeesError = e,
      );

  Future<Employee?> addEmployee(Map<String, dynamic> body) async {
    try {
      final employee = await dataSource.createEmployee(body);
      _employees = _withItem(_employees, employee, (e) => e.employeeId);
      notifyListeners();
      return employee;
    } catch (e) {
      _employeesError = e.toString();
      notifyListeners();
      return null;
    }
  }

  /// Trả về null nếu thành công, ngược lại là thông báo lỗi.
  Future<String?> setEmployeeGroup(int employeeId, String group) async {
    try {
      final updated = await dataSource.setEmployeeGroup(employeeId, group);
      _employees = [
        for (final e in _employees) e.employeeId == employeeId ? updated : e
      ];
      notifyListeners();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// Tên các nhóm đang có ở dự án và nhân viên, để chọn thay vì gõ lại.
  List<String> get groups => {
        for (final p in _projects) p.group?.trim() ?? '',
        for (final e in _employees) e.group?.trim() ?? '',
      }.where((g) => g.isNotEmpty).toList()
        ..sort();

  // ─── Projects ────────────────────────────────────────────────────────────────

  Future<void> fetchProjects() => _listen(
        'projects',
        dataSource.watchProjects,
        onLoading: (v) => _loadingProjects = v,
        onData: (list) => _projects = list,
        onError: (e) => _projectsError = e,
      );

  Future<Project?> addProject(Map<String, dynamic> body) async {
    try {
      final project = await dataSource.createProject(body);
      _projects = _withItem(_projects, project, (e) => e.projectId);
      notifyListeners();
      return project;
    } catch (e) {
      _projectsError = e.toString();
      notifyListeners();
      return null;
    }
  }

  // ─── Tasks ───────────────────────────────────────────────────────────────────

  Future<void> fetchTasks() => _listen(
        'tasks',
        dataSource.watchTasks,
        onLoading: (v) => _loadingTasks = v,
        onData: (list) => _tasks = list,
        onError: (e) => _tasksError = e,
      );

  Future<Task?> addTask(Map<String, dynamic> body) async {
    try {
      final task = await dataSource.createTask(body);
      _tasks = _withItem(_tasks, task, (e) => e.taskId);
      notifyListeners();
      return task;
    } catch (e) {
      _tasksError = e.toString();
      notifyListeners();
      return null;
    }
  }

  /// Self-service: update status of a task assigned to the current employee.
  Future<bool> updateMyTaskStatus(int taskId, String status) async {
    try {
      final updated = await dataSource.updateMyTaskStatus(taskId, status);
      _tasks = _tasks.map((t) => t.taskId == taskId ? updated : t).toList();
      notifyListeners();
      return true;
    } catch (e) {
      _tasksError = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Quản lý duyệt hoặc từ chối yêu cầu đổi trạng thái của nhân viên.
  Future<bool> reviewTaskStatus(int taskId, {required bool approve}) async {
    try {
      final updated =
          await dataSource.reviewTaskStatus(taskId, approve: approve);
      _tasks = _tasks.map((t) => t.taskId == taskId ? updated : t).toList();
      notifyListeners();
      return true;
    } catch (e) {
      _tasksError = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Manager-level full task update.
  Future<bool> updateTask(int taskId, Map<String, dynamic> body) async {
    try {
      final updated = await dataSource.updateTask(taskId, body);
      _tasks = _tasks.map((t) => t.taskId == taskId ? updated : t).toList();
      notifyListeners();
      return true;
    } catch (e) {
      _tasksError = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Self-service: load tasks assigned to the current employee.
  Future<void> fetchMyTasks() => _listen(
        'tasks',
        dataSource.watchMyTasks,
        onLoading: (v) => _loadingTasks = v,
        onData: (list) => _tasks = list,
        onError: (e) => _tasksError = e,
      );

  // ─── Attendance ──────────────────────────────────────────────────────────────

  Future<void> fetchAttendance() => _listen(
        'attendance',
        dataSource.watchAttendance,
        onLoading: (v) => _loadingAttendance = v,
        onData: (list) => _attendance = list,
        onError: (e) => _attendanceError = e,
      );

  Future<Attendance?> checkIn(int employeeId) async {
    try {
      final record = await ApiService.checkIn(employeeId);
      _attendance = [..._attendance, record];
      notifyListeners();
      return record;
    } catch (e) {
      _attendanceError = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<Attendance?> checkOut(int attendanceId) async {
    try {
      final updated = await ApiService.checkOut(attendanceId);
      _attendance = _attendance
          .map((a) => a.attendanceId == attendanceId ? updated : a)
          .toList();
      notifyListeners();
      return updated;
    } catch (e) {
      _attendanceError = e.toString();
      notifyListeners();
      return null;
    }
  }

  /// Self-service: load attendance history for the current employee.
  Future<void> fetchMyAttendance() => _listen(
        'attendance',
        dataSource.watchMyAttendance,
        onLoading: (v) => _loadingAttendance = v,
        onData: (list) => _attendance = list,
        onError: (e) => _attendanceError = e,
      );

  /// Self check-in (employeeId resolved server-side from JWT).
  Future<Attendance?> checkInSelf() async {
    try {
      final record = await dataSource.checkInSelf();
      _attendance = [..._attendance, record];
      notifyListeners();
      return record;
    } catch (e) {
      _attendanceError = e.toString();
      notifyListeners();
      return null;
    }
  }

  /// Self check-out (closes today's open attendance).
  Future<Attendance?> checkOutSelf() async {
    try {
      final updated = await dataSource.checkOutSelf();
      _attendance = _attendance
          .map((a) => a.attendanceId == updated.attendanceId ? updated : a)
          .toList();
      notifyListeners();
      return updated;
    } catch (e) {
      _attendanceError = e.toString();
      notifyListeners();
      return null;
    }
  }

  // ─── AI Suggestions ──────────────────────────────────────────────────────────

  Future<void> fetchSuggestions({
    required String taskTitle,
    String? taskDescription,
  }) async {
    _loadingSuggestions = true;
    _suggestionsError = null;
    _suggestions = [];
    notifyListeners();
    try {
      _suggestions = await dataSource.recommendEmployees(
        taskTitle: taskTitle,
        taskDescription: taskDescription,
      );
    } catch (e) {
      _suggestionsError = e.toString();
    } finally {
      _loadingSuggestions = false;
      notifyListeners();
    }
  }

  void clearSuggestions() {
    _suggestions = [];
    _suggestionsError = null;
    notifyListeners();
  }

  /// Xoá sạch dữ liệu đã cache của tài khoản vừa đăng xuất, tránh để lộ dữ liệu
  /// của người dùng cũ cho người đăng nhập kế tiếp.
  void clearAll() {
    _active.keys.toList().forEach(_stop);
    _employees = [];
    _projects = [];
    _tasks = [];
    _attendance = [];
    _suggestions = [];

    _loadingEmployees = false;
    _loadingProjects = false;
    _loadingTasks = false;
    _loadingAttendance = false;
    _loadingSuggestions = false;

    _employeesError = null;
    _projectsError = null;
    _tasksError = null;
    _attendanceError = null;
    _suggestionsError = null;

    notifyListeners();
  }
}
