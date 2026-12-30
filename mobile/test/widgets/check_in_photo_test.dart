// ignore_for_file: depend_on_referenced_packages
import 'dart:typed_data';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/i18n/language_provider.dart';
import 'package:task_management_system/models/attendance.dart';
import 'package:task_management_system/models/check_in_photo.dart';
import 'package:task_management_system/models/office_location.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/screens/attendance_screen.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';

import '../fake_camera.dart';

class _FakeSource implements DataSource {
  bool firebase = true;
  bool manager = false;
  List<Attendance> records = [];
  final checkIns = <CheckInPhoto?>[];
  final reviews = <(int, bool)>[];
  final photosRead = <int>[];
  Object? photoError;

  @override
  bool get isRealtime => firebase;
  @override
  bool get asksCheckInPhoto => firebase;
  @override
  bool get canManageTeam => manager;
  @override
  int? get myEmployeeId => 1;

  @override
  Stream<List<Attendance>> watchAttendance() => Stream.value(records);
  @override
  Stream<List<Attendance>> watchMyAttendance() => Stream.value(records);
  @override
  Future<List<OfficeLocation>> getOfficeLocations() async => const [];

  @override
  Future<Attendance> checkInSelf(
      {double? latitude,
      double? longitude,
      bool? isMocked,
      CheckInPhoto? photo}) async {
    checkIns.add(photo);
    return _record(99);
  }

  @override
  Future<Attendance> checkOutSelf(
          {double? latitude, double? longitude, bool? isMocked}) async =>
      _record(99);

  @override
  Future<void> reviewAttendance(int id, {required bool approve}) async =>
      reviews.add((id, approve));

  @override
  Future<Uint8List> getCheckInPhoto(int id) async {
    photosRead.add(id);
    if (photoError != null) throw photoError!;
    return FakeCamera.picture();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Attendance _record(
  int id, {
  int employeeId = 2,
  String photo = 'taken',
  Duration? age = const Duration(hours: 1),
  bool isMocked = false,
  bool inOffice = true,
  String date = '2026-12-24',
}) =>
    Attendance(
      attendanceId: id,
      employeeId: employeeId,
      employeeName: 'Bình',
      date: date,
      checkIn: '08:00:00',
      reviewStatus: 'PENDING_REVIEW',
      checkInOfficeName: 'Trụ sở',
      checkInDistanceMeters: 40,
      isMocked: isMocked,
      inOffice: inOffice,
      photo: photo,
      photoAt: age == null ? null : DateTime.now().subtract(age),
    );

void main() {
  late _FakeSource source;
  late FakeCamera camera;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dataSource = source = _FakeSource();
    CameraPlatform.instance = camera = FakeCamera();
  });
  tearDown(() => dataSource = RestDataSource());

  // Không dùng pumpAndSettle: bản đồ không bao giờ đứng yên. runAsync vì chụp,
  // đọc file và thu nhỏ ảnh là việc thật, không chạy theo đồng hồ giả.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await settle(tester);
    }
    expect(finder, findsOneWidget);
  }

  Future<void> show(WidgetTester tester,
      {Size size = const Size(390, 844), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => DataProvider()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: AttendanceScreen(mine: !source.manager),
      ),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text);
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await settle(tester);
  }

  Future<void> shoot(WidgetTester tester) async {
    await tap(tester, 'Chụp');
    await waitFor(tester, find.text('Dùng ảnh này'));
  }

  testWidgets('lần đầu hỏi ý kiến, chụp, xem lại rồi mới check-in',
      (tester) async {
    await show(tester);
    await tap(tester, 'Check-in');
    expect(find.text('Cho phép chụp mặt bạn khi check-in?'), findsOneWidget);
    expect(camera.opened, 0, reason: 'chưa đồng ý thì chưa mở camera');

    await tap(tester, 'Đồng ý và mở camera');
    expect(camera.running, 1);
    expect(camera.askedAudio, isFalse);
    await shoot(tester);
    expect(camera.running, 0, reason: 'xem lại ảnh thì camera phải tắt');
    expect(camera.lastFile!.existsSync(), isFalse,
        reason: 'không để ảnh gốc lại trên máy');
    expect(source.checkIns, isEmpty);

    await tap(tester, 'Dùng ảnh này');
    final photo = source.checkIns.single!;
    expect(photo.status, 'taken');
    expect(img.decodeJpg(photo.image!)!.width, 480);
    expect(
        find.text('Check-in thành công – chờ quản lý duyệt'), findsOneWidget);

    await tap(tester, 'Check-in');
    expect(find.text('Chụp'), findsOneWidget,
        reason: 'đồng ý rồi, không hỏi lại');
  });

  testWidgets('chụp lại dùng ảnh mới, quay lại thì không check-in',
      (tester) async {
    await show(tester);
    await tap(tester, 'Check-in');
    await tap(tester, 'Đồng ý và mở camera');
    await shoot(tester);
    await tap(tester, 'Chụp lại');
    expect(camera.running, 1);
    await tester.pageBack();
    await settle(tester);
    expect(camera.running, 0);
    expect(source.checkIns, isEmpty);
  });

  testWidgets('không đồng ý vẫn check-in được, lần sau hỏi lại',
      (tester) async {
    await show(tester);
    await tap(tester, 'Check-in');
    await tap(tester, 'Không chụp, vẫn check-in');
    expect(source.checkIns.single!.status, 'refused');
    expect(source.checkIns.single!.image, isNull);
    expect(camera.opened, 0);

    await tap(tester, 'Check-in');
    await tap(tester, 'Đồng ý và mở camera');
    await tap(tester, 'Không chụp, vẫn check-in');
    expect(source.checkIns.last!.status, 'refused');
    await tap(tester, 'Check-in');
    expect(find.text('Cho phép chụp mặt bạn khi check-in?'), findsOneWidget,
        reason: 'đổi ý ở màn camera là rút lại đồng ý');
  });

  testWidgets('lời đồng ý riêng cho từng nhân viên trên cùng máy',
      (tester) async {
    SharedPreferences.setMockInitialValues({'checkin_photo_consent_7': true});
    await show(tester);
    await tap(tester, 'Check-in');
    expect(find.text('Cho phép chụp mặt bạn khi check-in?'), findsOneWidget);
  });

  testWidgets('không có camera trước, hoặc chụp lỗi: vẫn có đường check-in',
      (tester) async {
    camera.lens = null;
    await show(tester);
    await tap(tester, 'Check-in');
    await tap(tester, 'Đồng ý và mở camera');
    expect(find.text('Không mở được camera trước'), findsOneWidget);

    camera
      ..lens = CameraLensDirection.front
      ..shootFails = true;
    await tap(tester, 'Thử lại');
    await tap(tester, 'Chụp');
    expect(find.text('Không mở được camera trước'), findsOneWidget);
    expect(camera.running, 0);
    await tap(tester, 'Check-in không có ảnh');
    expect(source.checkIns.single!.status, 'failed');
  });

  testWidgets('chặn quyền camera thì chỉ cách bật và tính là không chụp',
      (tester) async {
    camera.denied = true;
    await show(tester);
    await tap(tester, 'Check-in');
    await tap(tester, 'Đồng ý và mở camera');
    expect(find.text('App chưa được dùng camera'), findsOneWidget);
    await tap(tester, 'Check-in không có ảnh');
    expect(source.checkIns.single!.status, 'refused');
  });

  testWidgets('app ra nền thì tắt camera, quay lại thì mở lại', (tester) async {
    await show(tester);
    await tap(tester, 'Check-in');
    await tap(tester, 'Đồng ý và mở camera');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(tester);
    expect(camera.running, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(camera.running, 1);
    expect(find.text('Chụp'), findsOneWidget);
  });

  testWidgets('đã check-in hôm nay thì báo luôn, không mở camera',
      (tester) async {
    source.records = [
      _record(1,
          employeeId: 1,
          date: DateTime.now().toIso8601String().substring(0, 10))
    ];
    await show(tester);
    await tap(tester, 'Check-in');
    expect(find.text('Bạn đã check-in hôm nay và chưa check-out.'),
        findsOneWidget);
    expect(source.checkIns, isEmpty);
  });

  testWidgets('chế độ REST và nút Check-out không đụng tới camera',
      (tester) async {
    source.firebase = false;
    await show(tester);
    await tap(tester, 'Check-in');
    expect(source.checkIns, [null]);
    source.firebase = true;
    await tap(tester, 'Check-out');
    expect(find.byType(AttendanceScreen), findsOneWidget);
    expect(camera.opened, 0);
  });

  for (final (name, size, scale) in [
    ('dọc nhỏ', const Size(360, 640), 1.0),
    ('ngang', const Size(740, 340), 1.0),
    ('dọc chữ to', const Size(360, 640), 1.5),
  ]) {
    testWidgets('màn $name: các bước không tràn', (tester) async {
      await show(tester, size: size, textScale: scale);
      await tap(tester, 'Check-in');
      await tap(tester, 'Đồng ý và mở camera');
      expect(find.text('Chụp'), findsOneWidget);
      await shoot(tester);
    });
  }

  group('quản lý', () {
    setUp(() => source.manager = true);

    testWidgets('chỉ tải ảnh khi bấm xem, duyệt ngay dưới ảnh', (tester) async {
      source.records = [_record(5)];
      await show(tester);
      expect(source.photosRead, isEmpty);
      expect(find.text('Duyệt'), findsNothing);
      expect(find.textContaining('Trụ sở 40m · trong vùng'), findsOneWidget);

      await tap(tester, 'Xem ảnh rồi duyệt');
      expect(source.photosRead, [5]);
      expect(find.bySemanticsLabel('Ảnh check-in'), findsOneWidget);
      await tap(tester, 'Duyệt');
      expect(source.reviews, [(5, true)]);
      expect(find.text('Từ chối'), findsNothing, reason: 'khung ảnh đã đóng');
    });

    testWidgets('từ chối từ khung ảnh', (tester) async {
      source.records = [_record(5)];
      await show(tester);
      await tap(tester, 'Xem ảnh rồi duyệt');
      await tap(tester, 'Từ chối');
      expect(source.reviews, [(5, false)]);
    });

    testWidgets('tải ảnh lỗi thì báo và thử lại được', (tester) async {
      source
        ..records = [_record(5)]
        ..photoError = ApiException('Mất mạng', 0);
      await show(tester);
      await tap(tester, 'Xem ảnh rồi duyệt');
      expect(find.textContaining('Mất mạng'), findsOneWidget);
      source.photoError = null;
      await tap(tester, 'Thử lại');
      expect(find.bySemanticsLabel('Ảnh check-in'), findsOneWidget);
    });

    for (final (reason, record) in [
      ('không chụp ảnh', _record(5, photo: 'refused', age: null)),
      ('không có ảnh vì lỗi camera', _record(5, photo: 'failed', age: null)),
      ('ảnh đã hết hạn xem', _record(5, age: const Duration(days: 8))),
      ('ảnh đã hết hạn xem', _record(5, age: null)),
    ]) {
      testWidgets('lượt không xem được ảnh vẫn duyệt được: $reason',
          (tester) async {
        source.records = [record];
        await show(tester);
        expect(find.textContaining(reason), findsOneWidget);
        expect(find.textContaining('Xem ảnh'), findsNothing);
        await tap(tester, 'Duyệt');
        expect(source.reviews, [(5, true)]);
      });
    }

    testWidgets('thấy ngoài vùng và GPS giả', (tester) async {
      source.records = [
        _record(5, inOffice: false),
        _record(6, inOffice: false, isMocked: true),
      ];
      await show(tester);
      expect(find.textContaining('40m · ngoài vùng'), findsOneWidget);
      expect(find.textContaining('GPS giả'), findsOneWidget);
    });

    testWidgets('lượt của chính mình: xem được, không duyệt được',
        (tester) async {
      source.records = [_record(5, employeeId: 1)];
      await show(tester, size: const Size(740, 340));
      expect(find.text('Xem ảnh rồi duyệt'), findsNothing);
      await tester.ensureVisible(find.text('Xem ảnh').first);
      await tester.tap(find.text('Xem ảnh').first);
      await settle(tester);
      expect(source.photosRead, [5]);
      expect(find.text('Duyệt'), findsNothing);
    });
  });
}
