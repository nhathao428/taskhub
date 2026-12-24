import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/attendance.dart';
import '../providers/data_provider.dart';
import '../services/data_source.dart';
import '../theme/app_theme.dart';

/// Các lượt chấm công chờ quản lý duyệt. Không có lượt nào thì không chiếm chỗ.
class PendingReviews extends StatefulWidget {
  const PendingReviews({super.key});

  @override
  State<PendingReviews> createState() => _PendingReviewsState();
}

class _PendingReviewsState extends State<PendingReviews> {
  final _busy = <int>{};

  Future<void> _review(Attendance record, {required bool approve}) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = context.trOnce(approve ? 'Đã duyệt' : 'Đã từ chối');
    setState(() => _busy.add(record.attendanceId));

    var message = '$done: ${record.employeeName ?? ''}';
    var color = AppTheme.emerald500;
    try {
      await dataSource.reviewAttendance(record.attendanceId, approve: approve);
    } catch (e) {
      message = '$e';
      color = AppTheme.rose500;
    }
    if (mounted) setState(() => _busy.remove(record.attendanceId));
    messenger
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final pending = context
        .watch<DataProvider>()
        .attendance
        .where((a) => a.reviewStatus == 'PENDING_REVIEW')
        .toList();
    if (pending.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${context.tr('Chờ duyệt')} (${pending.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.slate900,
              )),
          const SizedBox(height: 8),
          for (final record in pending)
            _PendingCard(
              record: record,
              mine: record.employeeId == dataSource.myEmployeeId,
              busy: _busy.contains(record.attendanceId),
              onReview: (approve) => _review(record, approve: approve),
            ),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  final Attendance record;
  final bool mine;
  final bool busy;
  final ValueChanged<bool> onReview;

  const _PendingCard({
    required this.record,
    required this.mine,
    required this.busy,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final distance = record.checkInDistanceMeters;
    const height = Size.fromHeight(40);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.amber500),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(record.employeeName ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppTheme.slate900,
              )),
          const SizedBox(height: 2),
          Text(
            [
              '${record.date} ${record.checkIn}',
              distance == null
                  ? context.tr('Không có vị trí')
                  : '${record.checkInOfficeName ?? ''} ${distance}m'.trim(),
            ].join(' · '),
            style: const TextStyle(color: AppTheme.slate500, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          if (mine)
            Text(context.tr('Lượt của bạn, cần quản lý khác duyệt'),
                style: const TextStyle(color: AppTheme.slate500, fontSize: 12))
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : () => onReview(false),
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
                    onPressed: busy ? null : () => onReview(true),
                    style: ElevatedButton.styleFrom(
                      minimumSize: height,
                      padding: EdgeInsets.zero,
                      shape: shape,
                    ),
                    child: Text(context.tr('Duyệt')),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
