import 'dart:typed_data';

/// Kết quả bước chụp mặt khi check-in. Không có ảnh thì phải nói rõ vì sao, để
/// quản lý biết trước khi duyệt.
class CheckInPhoto {
  /// Khớp trường `photo` của lượt chấm công: taken / refused / failed.
  final String status;
  final Uint8List? image;

  const CheckInPhoto.taken(Uint8List this.image) : status = 'taken';
  const CheckInPhoto.refused()
      : status = 'refused',
        image = null;
  const CheckInPhoto.failed()
      : status = 'failed',
        image = null;
}

/// Hạn giữ ảnh. Quá hạn thì `firestore.rules` không cho ai đọc nữa; đổi số này
/// thì đổi cả ở đó.
const photoRetention = Duration(days: 7);
