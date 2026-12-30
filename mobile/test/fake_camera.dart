// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;

/// Camera giả: không có máy ảnh, "chụp" ra một ảnh vẽ bằng code.
class FakeCamera extends CameraPlatform {
  FakeCamera({this.lens = CameraLensDirection.front, this.denied = false});

  CameraLensDirection? lens;
  bool denied;
  bool shootFails = false;
  int opened = 0;
  int closed = 0;
  bool? askedAudio;
  File? lastFile;

  int get running => opened - closed;

  static Uint8List picture() => img.encodeJpg(
      img.Image(width: 720, height: 480)..clear(img.ColorRgb8(90, 140, 200)));

  @override
  Future<List<CameraDescription>> availableCameras() async => [
        const CameraDescription(
            name: 'sau',
            lensDirection: CameraLensDirection.back,
            sensorOrientation: 90),
        if (lens != null)
          CameraDescription(
              name: 'truoc', lensDirection: lens!, sensorOrientation: 270),
      ];

  @override
  Future<int> createCameraWithSettings(
      CameraDescription description, MediaSettings? settings) async {
    askedAudio = settings?.enableAudio;
    if (denied) throw PlatformException(code: 'CameraAccessDenied');
    return ++opened;
  }

  @override
  Future<void> initializeCamera(int cameraId,
      {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int id) =>
      Stream.value(CameraInitializedEvent(
          id, 720, 480, ExposureMode.auto, false, FocusMode.auto, false));

  // Không bao giờ phát: CameraController gọi .first nên stream không được đóng.
  @override
  Stream<CameraErrorEvent> onCameraError(int id) =>
      StreamController<CameraErrorEvent>.broadcast().stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<XFile> takePicture(int cameraId) async {
    if (shootFails) throw PlatformException(code: 'IOError');
    final dir = Directory.systemTemp.createTempSync('fake_camera');
    lastFile = File('${dir.path}/anh.jpg')..writeAsBytesSync(picture());
    return XFile(lastFile!.path);
  }

  @override
  Widget buildPreview(int cameraId) =>
      const ColoredBox(color: Color(0xFF5A8CC8));

  @override
  Future<void> dispose(int cameraId) async => closed++;
}
