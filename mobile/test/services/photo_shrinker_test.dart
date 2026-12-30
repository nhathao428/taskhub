import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:task_management_system/services/photo_shrinker.dart';

void main() {
  test('ảnh lớn được thu về cạnh dài 480 và dưới hạn mức', () async {
    final source = img.Image(width: 1600, height: 1200)
      ..clear(img.ColorRgb8(40, 90, 160));
    final small = await shrinkPhoto(img.encodeJpg(source));
    final result = img.decodeJpg(small)!;
    expect((result.width, result.height), (480, 360));
    expect(small.length, lessThan(maxPhotoBytes));
  });

  test('ảnh nhiễu khó nén nhất vẫn dưới hạn mức', () async {
    final random = Random(1);
    final source = img.Image(width: 480, height: 480);
    for (final pixel in source) {
      pixel.setRgb(
          random.nextInt(256), random.nextInt(256), random.nextInt(256));
    }
    final small = await shrinkPhoto(img.encodeJpg(source, quality: 100));
    expect(small.length, lessThanOrEqualTo(maxPhotoBytes));
  });

  test('xoay đúng chiều rồi bỏ hết thông tin kèm theo ảnh', () async {
    final source = img.Image(width: 200, height: 100);
    source.exif.imageIfd.orientation = 6;
    source.exif.imageIfd.make = 'MAY-CUA-AN';
    source.exif.gpsIfd.gpsLatitude = 10.77;
    final raw = img.encodeJpg(source);
    expect(String.fromCharCodes(raw), contains('MAY-CUA-AN'));

    final small = await shrinkPhoto(raw);
    expect(String.fromCharCodes(small), isNot(contains('MAY-CUA-AN')));
    expect(String.fromCharCodes(small), isNot(contains('Exif')));
    final result = img.decodeJpg(small)!;
    expect((result.width, result.height), (100, 200));
  });

  test('dữ liệu không phải ảnh thì báo lỗi', () {
    expect(shrinkPhoto(Uint8List.fromList([1, 2, 3])), throwsA(anything));
  });
}
