import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Ảnh lớn nhất được gửi lên, thấp hơn mức 150 KB mà `firestore.rules` chặn.
const maxPhotoBytes = 120 * 1024;

/// Thu ảnh từ máy ảnh về JPEG nhỏ, đủ để nhìn ra mặt. Vẽ lại từ điểm ảnh nên
/// thông tin kèm theo (vị trí, loại máy) không đi cùng.
Future<Uint8List> shrinkPhoto(Uint8List source) => compute(_shrink, source);

Uint8List _shrink(Uint8List source) {
  final decoded = img.decodeImage(source);
  if (decoded == null) throw const FormatException('Không đọc được ảnh');
  // Xoay điểm ảnh theo thẻ hướng trước khi bỏ thẻ, nếu không ảnh sẽ nằm ngang.
  var photo = img.bakeOrientation(decoded);
  if (photo.width > 480 || photo.height > 480) {
    photo = photo.width > photo.height
        ? img.copyResize(photo,
            width: 480, interpolation: img.Interpolation.average)
        : img.copyResize(photo,
            height: 480, interpolation: img.Interpolation.average);
  }
  photo.exif = img.ExifData();
  for (final quality in const [75, 50, 25]) {
    final jpeg = img.encodeJpg(photo, quality: quality);
    if (jpeg.length <= maxPhotoBytes) return jpeg;
  }
  throw const FormatException('Ảnh quá lớn');
}
