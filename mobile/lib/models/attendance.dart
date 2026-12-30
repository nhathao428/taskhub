import 'check_in_photo.dart';

class Attendance {
  final int attendanceId;
  final int? employeeId;
  final String? employeeName;
  final String date;
  final String checkIn;
  final String? checkOut;

  /// Trạng thái duyệt geofence: APPROVED / PENDING_REVIEW / REJECTED.
  final String? reviewStatus;

  final String? checkInOfficeName;

  /// Khoảng cách (m) tính tại thời điểm check-in.
  final int? checkInDistanceMeters;

  /// Các trường dưới chỉ có ở chế độ Firebase.
  final bool isMocked;
  final bool? inOffice;

  /// taken / refused / failed; null là lượt có từ trước khi app chụp ảnh.
  final String? photo;

  /// Lúc chụp; null khi không có ảnh hoặc ảnh đã bị xoá.
  final DateTime? photoAt;

  Attendance({
    required this.attendanceId,
    this.employeeId,
    this.employeeName,
    required this.date,
    required this.checkIn,
    this.checkOut,
    this.reviewStatus,
    this.checkInOfficeName,
    this.checkInDistanceMeters,
    this.isMocked = false,
    this.inOffice,
    this.photo,
    this.photoAt,
  });

  bool get photoExpired =>
      photoAt != null && DateTime.now().difference(photoAt!) > photoRetention;

  bool get canViewPhoto => photoAt != null && !photoExpired;

  factory Attendance.fromJson(Map<String, dynamic> json) {
    final employee = json['employee'] as Map<String, dynamic>?;
    final office = json['checkInOffice'] as Map<String, dynamic>?;
    return Attendance(
      attendanceId: json['attendanceId'] as int,
      employeeId: employee?['employeeId'] as int?,
      employeeName: employee != null
          ? '${employee['firstName']} ${employee['lastName']}'
          : null,
      date: json['date'] as String,
      checkIn: json['checkIn'] as String,
      checkOut: json['checkOut'] as String?,
      reviewStatus: json['reviewStatus'] as String?,
      checkInOfficeName: office?['name'] as String?,
      checkInDistanceMeters: (json['checkInDistanceMeters'] as num?)?.toInt(),
    );
  }
}
