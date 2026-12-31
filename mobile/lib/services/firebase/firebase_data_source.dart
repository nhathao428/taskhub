import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:latlong2/latlong.dart';

import '../../models/attendance.dart';
import '../../models/check_in_photo.dart';
import '../../models/employee.dart';
import '../../models/employee_suggestion.dart';
import '../../models/office_location.dart';
import '../../models/project.dart';
import '../../models/task.dart';
import '../../models/user.dart';
import '../api_service.dart' show ApiException;
import '../data_source.dart';
import 'ai_recommender.dart';

typedef _Json = Map<String, dynamic>;
typedef _Doc = DocumentSnapshot<_Json>;
typedef _NearOffice = ({String docId, OfficeLocation office, int distance});

/// Firebase Auth + Cloud Firestore, không qua backend. Phân quyền nằm ở
/// `firestore.rules`; các kiểm tra trong file này chỉ để báo lỗi dễ hiểu, không
/// phải lớp bảo vệ.
class FirebaseDataSource implements DataSource {
  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;

  _Json? _profile;
  void Function()? _onSessionExpired;

  FirebaseDataSource({fb.FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? fb.FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance {
    // Phiên mất từ phía server (tài khoản bị khoá, bị xoá, đổi mật khẩu).
    // AuthProvider tự bỏ qua nếu người dùng vốn đang ở trạng thái đăng xuất.
    _auth.authStateChanges().listen((user) {
      if (user == null) _onSessionExpired?.call();
    });
  }

  CollectionReference<_Json> get _users => _db.collection('users');
  CollectionReference<_Json> get _employees => _db.collection('employees');
  CollectionReference<_Json> get _projects => _db.collection('projects');
  CollectionReference<_Json> get _tasks => _db.collection('tasks');
  CollectionReference<_Json> get _offices => _db.collection('officeLocations');
  CollectionReference<_Json> get _attendance => _db.collection('attendance');
  CollectionReference<_Json> get _photos => _db.collection('attendancePhotos');

  String get _uid => _auth.currentUser!.uid;

  @override
  bool get isRealtime => true;

  @override
  bool get canManageTeam => _profile != null && _isManager;

  @override
  int? get myEmployeeId => _profile?['employeeId'] as int?;

  @override
  bool get asksTaskStatusApproval => true;

  @override
  bool get asksCheckInPhoto => true;

  @override
  set onSessionExpired(void Function()? handler) => _onSessionExpired = handler;

  @override
  Future<User?> restoreSession() => _guard(() async {
        // Phần tử đầu tiên của authStateChanges là phiên SDK vừa đọc lại từ máy;
        // currentUser có thể còn null nếu hỏi quá sớm.
        final account = await _auth.authStateChanges().first;
        return account == null ? null : _loadUser(account);
      });

  @override
  Future<User> login(String email, String password) => _guard(() async {
        final cred = await _auth.signInWithEmailAndPassword(
            email: email, password: password);
        return _loadUser(cred.user!);
      });

  @override
  Future<void> register(String username, String email, String password) =>
      _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(
            email: email, password: password);
        try {
          await _createProfile(cred.user!, username);
        } catch (_) {
          // Bỏ tài khoản dở dang để người dùng đăng ký lại được bằng email này.
          await cred.user!.delete();
          rethrow;
        }
        // Firebase đăng nhập luôn sau khi tạo tài khoản, còn app muốn người dùng
        // tự đăng nhập.
        await logout();
      });

  @override
  Future<void> logout() async {
    _profile = null;
    await _auth.signOut();
  }

  Future<User> _loadUser(fb.User account) async {
    var doc = await _users.doc(account.uid).get();
    if (!doc.exists) {
      // Tài khoản tạo bằng tay trong Console chưa có hồ sơ.
      await _createProfile(account, account.email!.split('@').first);
      doc = await _users.doc(account.uid).get();
    }
    final profile = _profile = doc.data()!;
    return User(
      token: '',
      username: profile['username'] as String,
      email: profile['email'] as String,
      role: profile['role'] as String,
    );
  }

  /// Tạo tài khoản và hồ sơ nhân viên trong một batch: có cả hai hoặc không có
  /// gì, giống `UserService.register` của backend. Vai trò luôn là EMPLOYEE —
  /// security rules không cho client tự chọn vai trò khác.
  Future<void> _createProfile(fb.User account, String username) async {
    final name = username.trim();
    final space = name.indexOf(' ');
    final firstName = space > 0 ? name.substring(0, space) : name;
    final lastName = space > 0 ? name.substring(space + 1).trim() : '';
    final employeeId = _newId();
    final batch = _db.batch()
      ..set(_users.doc(account.uid), {
        'username': name,
        'email': account.email,
        'role': 'EMPLOYEE',
        'employeeId': employeeId,
        'employeeName': '$firstName $lastName'.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(_employees.doc('$employeeId'), {
        ..._newEmployee(firstName: firstName, lastName: lastName),
        'uid': account.uid,
      });
    await _write(batch.commit());
  }

  @override
  Stream<List<Employee>> watchEmployees() => _watch(_employees, _employee);

  @override
  Future<Employee> createEmployee(Map<String, dynamic> body) => _guard(() async {
        final ref = _employees.doc('${_newId()}');
        await _write(ref.set(_newEmployee(
          firstName: body['firstName'] as String,
          lastName: body['lastName'] as String,
          position: body['position'] as String?,
          department: body['department'] as String?,
          group: body['group'] as String?,
        )));
        return _employee(await ref.get());
      });

  @override
  Future<Employee> setEmployeeGroup(int employeeId, String group) =>
      _guard(() async {
        final ref = _employees.doc('$employeeId');
        await _write(ref.update({'group': group.isEmpty ? null : group}));
        return _employee(await ref.get());
      });

  static _Json _newEmployee({
    required String firstName,
    required String lastName,
    String? position,
    String? department,
    String? group,
  }) =>
      {
        'uid': null,
        'firstName': firstName,
        'lastName': lastName,
        'position': position,
        'department': department,
        'group': group,
        'skills': null,
        'hiredAt': FieldValue.serverTimestamp(),
      };

  @override
  Stream<List<Project>> watchProjects() async* {
    if (_isManager) {
      yield* _watch(_projects, _project);
      return;
    }
    final me = await _guard(
        () => _employees.doc('${_requireProfile()['employeeId']}').get());
    final group = me.data()?['group'] as String?;
    if (group == null || group.isEmpty) {
      yield const [];
      return;
    }
    yield* _watch(_projects.where('group', isEqualTo: group), _project);
  }

  @override
  Future<Project> createProject(Map<String, dynamic> body) => _guard(() async {
        final ref = _projects.doc('${_newId()}');
        await _write(ref.set({
          'name': body['name'],
          'description': body['description'],
          'startDate': _requireDate(body['startDate'] as String),
          'endDate': _optionalDate(body['endDate'] as String?),
          'status': body['status'] ?? 'ongoing',
          'group': body['group'],
        }));
        return _project(await ref.get());
      });

  @override
  Stream<List<Task>> watchTasks() => _watch(_tasks, _task);

  @override
  Stream<List<Task>> watchMyTasks() =>
      _watch(_tasks.where('assignedToUid', isEqualTo: _uid), _task);

  @override
  Future<Task> createTask(Map<String, dynamic> body) => _guard(() async {
        final ref = _tasks.doc('${_newId()}');
        await _write(ref.set({
          'title': body['title'],
          'description': body['description'],
          'requiredSkills': body['requiredSkills'],
          'dueDate': _optionalDate(body['dueDate'] as String?),
          'status': body['status'] ?? 'pending',
          'completedAt': null,
          'pendingStatus': null,
          ...await _projectFields(body['projectId'] as int?),
          ...await _assigneeFields(body['assignedToId'] as int?),
        }));
        return _task(await ref.get());
      });

  @override
  Future<Task> updateTask(int taskId, Map<String, dynamic> body) => _guard(() async {
        final ref = _tasks.doc('$taskId');
        await _write(ref.update({
          for (final field in ['title', 'description', 'requiredSkills'])
            if (body[field] != null) field: body[field],
          if (body['dueDate'] != null)
            'dueDate': _optionalDate(body['dueDate'] as String),
          if (body['status'] != null) ..._statusFields(body['status'] as String),
          if (body['projectId'] != null)
            ...await _projectFields(body['projectId'] as int),
          if (body.containsKey('assignedToId'))
            ...await _assigneeFields(body['assignedToId'] as int?),
        }));
        return _task(await ref.get());
      });

  /// Nhân viên không ghi được `status` (luật Firestore chặn), chỉ ghi được
  /// `pendingStatus`: công việc đứng nguyên trạng thái cũ cho tới khi quản lý
  /// duyệt.
  @override
  Future<Task> updateMyTaskStatus(int taskId, String status) =>
      _guard(() async {
        final ref = _tasks.doc('$taskId');
        await _write(ref.update({'pendingStatus': status}));
        return _task(await ref.get());
      });

  @override
  Future<Task> reviewTaskStatus(int taskId, {required bool approve}) =>
      _guard(() async {
        final ref = _tasks.doc('$taskId');
        final wanted = _task(await ref.get()).pendingStatus;
        // Người khác vừa xử lý xong yêu cầu này: không ghi đè gì thêm.
        if (wanted == null) return _task(await ref.get());
        await _write(ref.update(
            approve ? _statusFields(wanted) : {'pendingStatus': null}));
        return _task(await ref.get());
      });

  /// Mọi lần đổi trạng thái thật đều xoá yêu cầu đang chờ: tránh để lại một yêu
  /// cầu cũ không còn đúng sau khi quản lý tự đổi trạng thái.
  static _Json _statusFields(String status) => {
        'status': status,
        'completedAt':
            status == 'completed' ? FieldValue.serverTimestamp() : null,
        'pendingStatus': null,
      };

  /// Firestore không có JOIN, nên tên dự án và tên người nhận được chép sẵn vào
  /// công việc: đọc danh sách công việc chỉ tốn đúng một lượt đọc mỗi dòng.
  Future<_Json> _projectFields(int? projectId) async {
    if (projectId == null) return {'projectId': null, 'projectName': null};
    final project = await _projects.doc('$projectId').get();
    if (!project.exists) throw ApiException('Không tìm thấy dự án', 404);
    return {'projectId': projectId, 'projectName': project['name']};
  }

  Future<_Json> _assigneeFields(int? employeeId) async {
    if (employeeId == null) {
      return {'assignedToId': null, 'assignedToUid': null, 'assignedToName': null};
    }
    final doc = await _employees.doc('$employeeId').get();
    if (!doc.exists) throw ApiException('Không tìm thấy nhân viên', 404);
    return {
      'assignedToId': employeeId,
      'assignedToUid': doc['uid'],
      'assignedToName': _employee(doc).fullName,
    };
  }

  /// Chỉ 30 ngày gần nhất: mỗi bản ghi là một lượt đọc, nghe cả lịch sử của mọi
  /// người sẽ ăn hết hạn mức miễn phí khi dữ liệu lớn dần.
  @override
  Stream<List<Attendance>> watchAttendance() {
    unawaited(_cleanUpPhotos());
    return _watch(
        _attendance.where('checkInAt',
            isGreaterThan: DateTime.now().subtract(const Duration(days: 30))),
        _attendanceRecord);
  }

  @override
  Stream<List<Attendance>> watchMyAttendance() =>
      _watch(_attendance.where('uid', isEqualTo: _uid), _attendanceRecord)
          .map((mine) {
        unawaited(_deletePhotos(
            mine.where((a) => a.photoExpired).map((a) => a.attendanceId)));
        return mine;
      });

  /// Gói miễn phí không có tự xoá theo hạn (TTL) lẫn hàm chạy theo lịch, nên
  /// app tự xoá mỗi khi có người mở: quản lý xoá của mọi người, nhân viên xoá
  /// của mình. Ảnh quá hạn mà chưa kịp xoá thì security rules đã khoá, không ai
  /// đọc được.
  Future<void> _cleanUpPhotos() async {
    try {
      final expired = await _attendance
          .where('photoAt', isLessThan: DateTime.now().subtract(photoRetention))
          .limit(200)
          .get(const GetOptions(source: Source.server));
      await _deletePhotos(expired.docs.map(_idOf));
    } catch (_) {/* lần mở sau xoá tiếp */}
  }

  final _deletingPhotos = <int>{};

  Future<void> _deletePhotos(Iterable<int> attendanceIds) async {
    for (final id in attendanceIds.toList()) {
      // Danh sách phát lại sau mỗi lần xoá; mỗi ảnh chỉ thử một lần.
      if (!_deletingPhotos.add(id)) continue;
      try {
        await _write((_db.batch()
              ..delete(_photos.doc('$id'))
              ..update(_attendance.doc('$id'), {'photoAt': null}))
            .commit());
      } catch (_) {/* máy khác xoá trước, hoặc mất mạng */}
    }
  }

  @override
  Future<List<OfficeLocation>> getOfficeLocations() => _guard(() async =>
      (await _activeOffices()).map(_office).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Future<List<_Doc>> _activeOffices() async =>
      (await _offices.where('status', isEqualTo: 'ACTIVE').get()).docs;

  /// Lượt nào cũng chờ quản lý nhìn ảnh rồi duyệt; trong hay ngoài bán kính văn
  /// phòng gần nhất chỉ là thông tin cho quản lý. Toạ độ chỉ dùng để tính ở đây,
  /// không lưu lại.
  @override
  Future<Attendance> checkInSelf(
          {double? latitude,
          double? longitude,
          bool? isMocked,
          CheckInPhoto? photo}) =>
      _guard(() async {
        if (await _openCheckInToday() != null) {
          throw ApiException(
              'Bạn đã check-in hôm nay và chưa check-out.', 422);
        }
        final mocked = isMocked ?? false;
        _NearOffice? near;
        if (latitude != null && longitude != null && !mocked) {
          near = _nearest(await _activeOffices(), latitude, longitude);
        }
        final inOffice =
            near != null && near.distance <= near.office.radiusMeters;
        final profile = _requireProfile();
        final id = '${_newId()}';
        final ref = _attendance.doc(id);
        final image = photo?.image;
        final batch = _db.batch();
        batch.set(ref, {
          'uid': _uid,
          'employeeId': profile['employeeId'],
          'employeeName': profile['employeeName'],
          // Giờ của server Google, không phải giờ điện thoại: chỉnh đồng hồ máy
          // không gian lận được.
          'checkInAt': FieldValue.serverTimestamp(),
          'checkOutAt': null,
          'officeId': near?.docId,
          'officeName': near?.office.name,
          'distanceMeters': near?.distance,
          'isMocked': mocked,
          'inOffice': inOffice,
          'photo': photo?.status ?? 'failed',
          'photoAt': image == null ? null : FieldValue.serverTimestamp(),
          'reviewStatus': 'PENDING_REVIEW',
        });
        if (image != null) {
          batch.set(_photos.doc(id), {
            'uid': _uid,
            'takenAt': FieldValue.serverTimestamp(),
            'image': Blob(image),
          });
        }
        await _write(batch.commit());
        return _attendanceRecord(await ref.get());
      });

  @override
  Future<Attendance> checkOutSelf(
          {double? latitude, double? longitude, bool? isMocked}) =>
      _guard(() async {
        final open = await _openCheckInToday();
        if (open == null) {
          throw ApiException('Hôm nay bạn chưa check-in.', 422);
        }
        await _write(open.update({
          'checkOutAt': FieldValue.serverTimestamp(),
          if (isMocked ?? false) ...{
            'isMocked': true,
            'reviewStatus': 'PENDING_REVIEW',
          },
        }));
        return _attendanceRecord(await open.get());
      });

  @override
  Future<void> reviewAttendance(int attendanceId, {required bool approve}) =>
      _guard(() async {
        final ref = _attendance.doc('$attendanceId');
        try {
          await _write(
              ref.update({'reviewStatus': approve ? 'APPROVED' : 'REJECTED'}));
        } on FirebaseException {
          final now = await ref.get(const GetOptions(source: Source.server));
          if (now.data()?['reviewStatus'] == 'PENDING_REVIEW') rethrow;
          throw ApiException('Lượt này đã được quản lý khác xử lý.', 409);
        }
      });

  @override
  Future<Uint8List> getCheckInPhoto(int attendanceId) => _guard(() async {
        final doc = await _photos
            .doc('$attendanceId')
            .get(const GetOptions(source: Source.server))
            .timeout(_timeout);
        final image = doc.data()?['image'] as Blob?;
        if (image == null) throw ApiException('Ảnh này đã được xoá.', 404);
        return image.bytes;
      });

  /// Đọc thẳng từ server, bỏ qua cache: vừa chắc chắn dữ liệu mới nhất, vừa bắt
  /// buộc có mạng — chấm công offline sẽ mang giờ lúc đồng bộ, sai nghiệp vụ.
  Future<DocumentReference<_Json>?> _openCheckInToday() async {
    final open = await _attendance
        .where('uid', isEqualTo: _uid)
        .where('checkOutAt', isNull: true)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    final now = DateTime.now();
    final today = open.docs.where((d) {
      final at = (d['checkInAt'] as Timestamp).toDate();
      return at.year == now.year && at.month == now.month && at.day == now.day;
    }).toList()
      ..sort((a, b) => _idOf(b).compareTo(_idOf(a)));
    return today.isEmpty ? null : today.first.reference;
  }

  static _NearOffice? _nearest(List<_Doc> offices, double lat, double lng) {
    const haversine = Distance(calculator: Haversine());
    _NearOffice? best;
    for (final doc in offices) {
      final office = _office(doc);
      final distance = haversine(
              LatLng(lat, lng), LatLng(office.latitude, office.longitude))
          .round();
      if (best == null || distance < best.distance) {
        best = (docId: doc.id, office: office, distance: distance);
      }
    }
    return best;
  }

  @override
  Future<List<EmployeeSuggestion>> recommendEmployees(
          {required String taskTitle, String? taskDescription}) =>
      _guard(() async {
        final since = DateTime.now().subtract(const Duration(days: 30));
        final results = await Future.wait([
          _employees.get(),
          _tasks.get(),
          _attendance.where('checkInAt', isGreaterThan: since).get(),
        ]);
        _Json withId(_Doc d) => {...d.data()!, 'id': _idOf(d)};
        return AiRecommender().recommend(
          taskTitle: taskTitle,
          taskDescription: taskDescription,
          employees: results[0].docs.map(withId).toList(),
          tasks: results[1].docs.map(withId).toList(),
          attendance: results[2].docs.map(withId).toList(),
        );
      });

  static int _idOf(_Doc doc) => int.parse(doc.id);

  // Đọc qua data()![...] chứ không qua doc[...]: field bị thiếu (bản ghi thêm tay
  // trong Console) sẽ ra null thay vì ném lỗi làm hỏng cả danh sách.

  static Employee _employee(_Doc doc) {
    final d = doc.data()!;
    return Employee(
      employeeId: _idOf(doc),
      firstName: d['firstName'] as String,
      lastName: d['lastName'] as String,
      position: d['position'] as String?,
      department: d['department'] as String?,
      group: d['group'] as String?,
      hiredAt: _time(d, 'hiredAt')?.toIso8601String(),
      hasAccount: d['uid'] != null,
    );
  }

  static Project _project(_Doc doc) =>
      Project.fromJson({...doc.data()!, 'projectId': _idOf(doc)});

  static Task _task(_Doc doc) {
    final d = doc.data()!;
    return Task(
      taskId: _idOf(doc),
      title: d['title'] as String,
      description: d['description'] as String?,
      dueDate: d['dueDate'] as String?,
      status: d['status'] as String? ?? 'pending',
      pendingStatus: d['pendingStatus'] as String?,
      projectId: d['projectId'] as int?,
      projectName: d['projectName'] as String?,
      assignedToId: d['assignedToId'] as int?,
      assignedToName: d['assignedToName'] as String?,
    );
  }

  /// Văn phòng thường được thêm tay trong Console nên ID có thể là chuỗi tự
  /// sinh; app chỉ hiển thị, không dùng `id` này để tra cứu.
  static OfficeLocation _office(_Doc doc) => OfficeLocation.fromJson(
      {...doc.data()!, 'id': int.tryParse(doc.id) ?? doc.id.hashCode});

  static Attendance _attendanceRecord(_Doc doc) {
    final d = doc.data()!;
    // Bản ghi vừa tạo, server chưa kịp xác nhận: giờ còn null, tạm lấy giờ máy
    // rồi stream sẽ phát lại với giờ server.
    final checkIn = _time(d, 'checkInAt') ?? DateTime.now();
    return Attendance(
      attendanceId: _idOf(doc),
      employeeId: d['employeeId'] as int?,
      employeeName: d['employeeName'] as String?,
      date: checkIn.toIso8601String().substring(0, 10),
      checkIn: checkIn.toIso8601String().substring(11, 19),
      checkOut:
          _time(d, 'checkOutAt')?.toIso8601String().substring(11, 19),
      reviewStatus: d['reviewStatus'] as String?,
      checkInOfficeName: d['officeName'] as String?,
      checkInDistanceMeters: d['distanceMeters'] as int?,
      isMocked: d['isMocked'] == true,
      inOffice: d['inOffice'] as bool?,
      photo: d['photo'] as String?,
      photoAt: _time(d, 'checkInAt') == null && d['photo'] == 'taken'
          ? checkIn
          : _time(d, 'photoAt'),
    );
  }

  static DateTime? _time(_Json data, String field) =>
      (data[field] as Timestamp?)?.toDate();

  static const _timeout = Duration(seconds: 15);

  bool get _isManager =>
      const ['MANAGER', 'ADMIN'].contains(_requireProfile()['role']);

  _Json _requireProfile() =>
      _profile ?? (throw ApiException('Bạn chưa đăng nhập.', 401));

  static final _random = Random();

  /// Model của app dùng khoá số nguyên (khớp backend) nên không dùng ID chuỗi
  /// tự sinh của Firestore. Mili giây + 3 số ngẫu nhiên: vẫn tăng dần theo thời
  /// gian, và nằm trong giới hạn số nguyên an toàn của JavaScript (bản web).
  static int _newId() =>
      DateTime.now().millisecondsSinceEpoch * 1000 + _random.nextInt(1000);

  /// Lắng nghe real-time, sắp theo ID (tức theo thứ tự tạo) như API cũ. Bản ghi
  /// thêm tay trong Console phải có Document ID là số, nếu không sẽ bị bỏ qua.
  static Stream<List<T>> _watch<T>(
          Query<_Json> query, T Function(_Doc) convert) =>
      _confirmedByServer(query).map((snapshot) {
        final docs = snapshot.docs
            .where((d) => int.tryParse(d.id) != null)
            .toList()
          ..sort((a, b) => _idOf(a).compareTo(_idOf(b)));
        return docs.map(convert).toList();
      }).handleError((Object e) => throw _translate(e));

  /// Bỏ các kết quả Firestore lấy từ cache: chúng chưa qua security rules, có
  /// thể là dữ liệu của tài khoản đăng nhập trước trên cùng máy.
  static Stream<QuerySnapshot<_Json>> _confirmedByServer(Query<_Json> query) {
    var confirmed = false;
    return query.snapshots(includeMetadataChanges: true).where((snapshot) {
      if (!snapshot.metadata.isFromCache) return confirmed = true;
      // Mất mạng ngay từ đầu: Firestore trả về danh sách rỗng từ cache. Báo lỗi
      // thay vì hiện "chưa có dữ liệu"; có mạng lại thì stream tự cập nhật.
      if (!confirmed && snapshot.docs.isEmpty) {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      }
      return false;
    });
  }

  /// Khi mất mạng, Firestore xếp lệnh ghi vào hàng đợi và Future không bao giờ
  /// xong; không có timeout thì nút bấm sẽ quay mãi.
  static Future<void> _write(Future<void> write) => write.timeout(_timeout);

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      throw _translate(e);
    }
  }

  static Object translateError(Object e) => _translate(e);

  static Object _translate(Object e) {
    if (e is TimeoutException) {
      return ApiException(
          'Không kết nối được Firebase, kiểm tra mạng và thử lại', 0);
    }
    if (e is! FirebaseException) return e;
    return switch (e.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' =>
        ApiException('Email hoặc mật khẩu không đúng.', 401),
      'email-already-in-use' =>
        ApiException('Email này đã được đăng ký.', 409),
      'invalid-email' => ApiException('Email không hợp lệ', 400),
      'weak-password' => ApiException('Mật khẩu quá yếu.', 400),
      'user-disabled' => ApiException('Tài khoản đã bị khoá.', 403),
      'too-many-requests' => ApiException(
          'Bạn thử sai quá nhiều lần, vui lòng đợi ít phút.', 429),
      'operation-not-allowed' => ApiException(
          'Chưa bật đăng nhập Email/Password trong Firebase Console.', 403),
      'permission-denied' =>
        ApiException('Bạn không có quyền thực hiện thao tác này.', 403),
      'not-found' => ApiException('Không tìm thấy dữ liệu.', 404),
      'resource-exhausted' => ApiException(
          'Đã hết hạn mức Firebase miễn phí hôm nay, thử lại vào ngày mai.',
          429),
      'network-request-failed' || 'unavailable' => ApiException(
          'Không kết nối được Firebase, kiểm tra mạng và thử lại', 0),
      _ => ApiException('Lỗi Firebase (${e.code})', 500),
    };
  }

  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String _requireDate(String value) {
    if (!_datePattern.hasMatch(value) || DateTime.tryParse(value) == null) {
      throw ApiException('Ngày không hợp lệ, nhập theo dạng YYYY-MM-DD', 400);
    }
    return value;
  }

  static String? _optionalDate(String? value) =>
      value == null ? null : _requireDate(value);
}
