import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/language_provider.dart';
import '../models/check_in_photo.dart';
import '../services/photo_shrinker.dart';
import '../theme/app_theme.dart';
import '../widgets/gradient_button.dart';

/// Xin đồng ý (lần đầu), mở camera trước, chụp, xem lại. Trả về null nếu người
/// dùng quay lại mà không check-in.
///
/// Lời đồng ý lưu trên máy theo từng nhân viên; chọn không chụp là rút lại, lần
/// sau app hỏi lại từ đầu.
class CheckInPhotoScreen extends StatefulWidget {
  final int? employeeId;

  const CheckInPhotoScreen({super.key, required this.employeeId});

  static Future<CheckInPhoto?> open(BuildContext context, int? employeeId) =>
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => CheckInPhotoScreen(employeeId: employeeId)));

  @override
  State<CheckInPhotoScreen> createState() => _CheckInPhotoScreenState();
}

enum _Step { loading, consent, camera, review, failed }

class _CheckInPhotoScreenState extends State<CheckInPhotoScreen>
    with WidgetsBindingObserver {
  static const _timeout = Duration(seconds: 15);

  var _step = _Step.loading;
  CameraController? _camera;
  Uint8List? _image;
  bool _shooting = false;
  bool _opening = false;

  /// Người dùng không cấp quyền camera cho app, khác với máy ảnh hỏng.
  bool _permissionDenied = false;

  String get _consentKey => 'checkin_photo_consent_${widget.employeeId}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _begin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Camera phải trả lại cho hệ thống khi app ra nền. Hộp thoại xin quyền cũng
    // làm app "inactive", nhưng lúc đó _camera chưa được gán.
    if (state == AppLifecycleState.inactive && _camera != null) {
      _closeCamera();
      if (_step == _Step.camera) setState(() => _step = _Step.loading);
    } else if (state == AppLifecycleState.resumed &&
        _step == _Step.loading &&
        _camera == null &&
        !_opening) {
      _openCamera();
    }
  }

  Future<void> _begin() async {
    _opening = true;
    final prefs = await SharedPreferences.getInstance();
    _opening = false;
    if (!mounted) return;
    if (prefs.getBool(_consentKey) ?? false) {
      await _openCamera();
    } else {
      setState(() => _step = _Step.consent);
    }
  }

  Future<void> _agree() async {
    setState(() => _step = _Step.loading);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_consentKey, true);
    if (mounted) await _openCamera();
  }

  Future<void> _refuse() async {
    final navigator = Navigator.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_consentKey);
    navigator.pop(const CheckInPhoto.refused());
  }

  Future<void> _openCamera() async {
    if (_opening) return;
    _opening = true;
    setState(() {
      _step = _Step.loading;
      _image = null;
      _permissionDenied = false;
    });
    CameraController? camera;
    try {
      final front = (await availableCameras().timeout(_timeout)).firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => throw CameraException('NoFrontCamera', null));
      // enableAudio: false để app không xin quyền micro.
      camera = CameraController(front, ResolutionPreset.medium,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      // Lần đầu, bước này chờ cả lúc người dùng đọc hộp thoại xin quyền camera.
      await camera.initialize().timeout(const Duration(minutes: 1));
      if (!mounted) {
        await camera.dispose();
        return;
      }
      setState(() {
        _camera = camera;
        _step = _Step.camera;
      });
    } catch (e) {
      unawaited(camera?.dispose());
      _fail(e);
    } finally {
      _opening = false;
    }
  }

  void _fail(Object error) {
    if (!mounted) return;
    setState(() {
      _step = _Step.failed;
      _permissionDenied =
          error is CameraException && error.code.startsWith('CameraAccess');
    });
  }

  void _closeCamera() {
    final camera = _camera;
    _camera = null;
    unawaited(camera?.dispose());
  }

  Future<void> _shoot() async {
    setState(() => _shooting = true);
    try {
      final file = await _camera!.takePicture().timeout(_timeout);
      final Uint8List raw;
      try {
        raw = await file.readAsBytes();
      } finally {
        // Plugin để file ảnh gốc trong bộ nhớ tạm của app.
        if (!kIsWeb)
          unawaited(File(file.path).delete().then((_) {}, onError: (_) {}));
      }
      final image = await shrinkPhoto(raw);
      if (!mounted) return;
      _closeCamera();
      setState(() {
        _image = image;
        _step = _Step.review;
      });
    } catch (e) {
      _closeCamera();
      _fail(e);
    } finally {
      if (mounted) setState(() => _shooting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.slate50,
        appBar: AppBar(title: Text(context.tr('Chụp mặt khi check-in'))),
        body: SafeArea(
          child: switch (_step) {
            _Step.loading => const Center(child: CircularProgressIndicator()),
            _Step.consent => _message(
                icon: Icons.face_rounded,
                title: context.tr('Cho phép chụp mặt bạn khi check-in?'),
                lines: [
                  context.tr(
                      'Mỗi lần check-in, app chụp một ảnh khuôn mặt và gửi kèm vị trí để quản lý xác nhận đúng người.'),
                  context.tr('Chỉ bạn và quản lý xem được ảnh.'),
                  context.tr(
                      'App không tự nhận diện khuôn mặt và không dùng ảnh vào việc khác.'),
                  context.tr(
                      'Sau {days} ngày không ai xem được ảnh nữa, app xoá ảnh ở lần mở kế tiếp.',
                      {'days': photoRetention.inDays}),
                  context.tr(
                      'Không đồng ý vẫn check-in được, quản lý sẽ thấy là không có ảnh.'),
                ],
                action: context.tr('Đồng ý và mở camera'),
                onAction: _agree,
                skip: context.tr('Không chụp, vẫn check-in'),
                onSkip: _refuse,
              ),
            _Step.failed => _message(
                icon: Icons.no_photography_rounded,
                title: context.tr(_permissionDenied
                    ? 'App chưa được dùng camera'
                    : 'Không mở được camera trước'),
                lines: [
                  context.tr(_permissionDenied
                      ? 'Bật quyền Camera cho TaskHub trong cài đặt của điện thoại rồi thử lại.'
                      : 'Đóng ứng dụng khác đang dùng camera rồi thử lại.'),
                  context.tr(
                      'Vẫn check-in được khi không có ảnh, quản lý sẽ xem và duyệt.'),
                ],
                action: context.tr('Thử lại'),
                onAction: _openCamera,
                skip: context.tr('Check-in không có ảnh'),
                onSkip: _permissionDenied
                    ? _refuse
                    : () =>
                        Navigator.of(context).pop(const CheckInPhoto.failed()),
              ),
            _Step.camera => _picture(
                child: CameraPreview(_camera!),
                hint: context.tr('Nhìn thẳng vào camera, đủ sáng'),
                action: context.tr('Chụp'),
                icon: Icons.camera_alt_rounded,
                loading: _shooting,
                onAction: _shoot,
                other: context.tr('Không chụp, vẫn check-in'),
                onOther: _shooting ? null : _refuse,
              ),
            _Step.review => _picture(
                child: Image.memory(_image!, fit: BoxFit.contain),
                hint: context.tr('Ảnh gửi rồi thì không đổi được'),
                action: context.tr('Dùng ảnh này'),
                icon: Icons.check_rounded,
                onAction: () =>
                    Navigator.of(context).pop(CheckInPhoto.taken(_image!)),
                other: context.tr('Chụp lại'),
                onOther: _openCamera,
              ),
          },
        ),
      );

  Widget _message({
    required IconData icon,
    required String title,
    required List<String> lines,
    required String action,
    required VoidCallback onAction,
    required String skip,
    required VoidCallback onSkip,
  }) =>
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(icon, size: 56, color: AppTheme.brand600),
                const SizedBox(height: 14),
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.slate900)),
                const SizedBox(height: 16),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6, right: 10),
                          child: Icon(Icons.circle,
                              size: 6, color: AppTheme.brand500),
                        ),
                        Expanded(
                          child: Text(line,
                              style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: AppTheme.slate700)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                GradientButton(label: action, onPressed: onAction),
                const SizedBox(height: 8),
                TextButton(onPressed: onSkip, child: Text(skip)),
              ],
            ),
          ),
        ),
      );

  Widget _picture({
    required Widget child,
    required String hint,
    required String action,
    required IconData icon,
    required VoidCallback onAction,
    required String other,
    required VoidCallback? onOther,
    bool loading = false,
  }) {
    final frame = Center(
      child: ClipRRect(borderRadius: BorderRadius.circular(18), child: child),
    );
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.slate500, fontSize: 13)),
        const SizedBox(height: 12),
        GradientButton(
            label: action, icon: icon, loading: loading, onPressed: onAction),
        const SizedBox(height: 4),
        TextButton(onPressed: onOther, child: Text(other)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth > box.maxHeight
            ? Row(children: [
                Expanded(child: frame),
                const SizedBox(width: 16),
                SizedBox(
                    width: box.maxWidth * 0.42,
                    child:
                        Center(child: SingleChildScrollView(child: controls))),
              ])
            : Column(children: [
                Expanded(child: frame),
                const SizedBox(height: 14),
                controls,
              ]),
      ),
    );
  }
}
