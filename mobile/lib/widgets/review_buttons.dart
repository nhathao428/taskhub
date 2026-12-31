import 'package:flutter/material.dart';

import '../i18n/language_provider.dart';
import '../theme/app_theme.dart';

/// Cặp nút Duyệt / Từ chối, dùng chung cho duyệt chấm công và duyệt yêu cầu
/// đổi trạng thái công việc.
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
