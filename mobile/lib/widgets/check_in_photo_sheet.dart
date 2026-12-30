import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../i18n/language_provider.dart';
import '../models/attendance.dart';
import '../services/data_source.dart';
import '../theme/app_theme.dart';

/// Một dòng về vị trí và ảnh của lượt check-in, để quản lý biết đang duyệt gì.
/// Lượt cũ và chế độ REST không có các thông tin này thì chỉ còn khoảng cách.
String checkInDetails(BuildContext context, Attendance a) {
  final distance = a.checkInDistanceMeters;
  return [
    if (a.isMocked)
      context.tr('GPS giả')
    else if (distance == null)
      context.tr('Không có vị trí')
    else
      '${a.checkInOfficeName ?? ''} ${distance}m'.trim(),
    if (!a.isMocked && distance != null && a.inOffice != null)
      context.tr(a.inOffice! ? 'trong vùng' : 'ngoài vùng'),
    if (a.photo == 'refused') context.tr('không chụp ảnh'),
    if (a.photo == 'failed') context.tr('không có ảnh vì lỗi camera'),
    if (a.photo == 'taken' && !a.canViewPhoto) context.tr('ảnh đã hết hạn xem'),
  ].join(' · ');
}

/// Mở ảnh check-in. Ảnh chỉ tải khi bấm xem, không lưu lại trên máy.
/// [onReview] khác null thì có nút duyệt ngay dưới ảnh.
Future<void> showCheckInPhoto(BuildContext context, Attendance record,
        {ValueChanged<bool>? onReview}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) => _PhotoSheet(record: record, onReview: onReview),
    );

class _PhotoSheet extends StatefulWidget {
  final Attendance record;
  final ValueChanged<bool>? onReview;

  const _PhotoSheet({required this.record, this.onReview});

  @override
  State<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends State<_PhotoSheet> {
  late Future<Uint8List> _photo =
      dataSource.getCheckInPhoto(widget.record.attendanceId);

  void _review(bool approve) {
    Navigator.of(context).pop();
    widget.onReview!(approve);
  }

  Widget _error(Object error) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('$error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.rose500)),
          ),
          TextButton(
            onPressed: () => setState(() {
              _photo = dataSource.getCheckInPhoto(widget.record.attendanceId);
            }),
            child: Text(context.tr('Thử lại')),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(record.employeeName ?? '',
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: AppTheme.slate900)),
          const SizedBox(height: 2),
          Text('Check-in ${record.date} ${record.checkIn}',
              style: const TextStyle(color: AppTheme.slate700, fontSize: 13)),
          Text(checkInDetails(context, record),
              style: const TextStyle(color: AppTheme.slate500, fontSize: 13)),
          const SizedBox(height: 12),
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.5,
            child: FutureBuilder<Uint8List>(
              future: _photo,
              builder: (_, snapshot) => switch (snapshot) {
                AsyncSnapshot(connectionState: ConnectionState.waiting) =>
                  const Center(child: CircularProgressIndicator()),
                AsyncSnapshot(hasError: true) => _error(snapshot.error!),
                _ => ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.memory(snapshot.data!,
                        fit: BoxFit.contain,
                        semanticLabel: context.tr('Ảnh check-in'),
                        errorBuilder: (_, __, ___) =>
                            _error(context.tr('Ảnh bị hỏng, không xem được'))),
                  ),
              },
            ),
          ),
          if (widget.onReview != null) ...[
            const SizedBox(height: 14),
            ReviewButtons(onReview: _review),
          ],
        ],
      ),
    );
  }
}

class ReviewButtons extends StatelessWidget {
  /// null: đang gửi, khoá nút.
  final ValueChanged<bool>? onReview;

  const ReviewButtons({super.key, required this.onReview});

  @override
  Widget build(BuildContext context) {
    const height = Size.fromHeight(40);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onReview == null ? null : () => onReview!(false),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.rose500,
              side: const BorderSide(color: AppTheme.rose500),
              minimumSize: height,
              padding: EdgeInsets.zero,
              shape: shape,
            ),
            child: Text(context.tr('Từ chối')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ElevatedButton(
            onPressed: onReview == null ? null : () => onReview!(true),
            style: ElevatedButton.styleFrom(
              minimumSize: height,
              padding: EdgeInsets.zero,
              shape: shape,
            ),
            child: Text(context.tr('Duyệt')),
          ),
        ),
      ],
    );
  }
}
