import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

const double kChatMaxWidth = 960;

/// Giữ nội dung chat ở giữa và không quá rộng trên máy tính bảng.
class ChatPane extends StatelessWidget {
  final Widget child;
  const ChatPane({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kChatMaxWidth),
            child: child,
          ),
        ),
      );
}

class ChatNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  const ChatNotice({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: AppTheme.slate400),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.slate500, fontSize: 14),
              ),
            ],
          ),
        ),
      );
}

void showChatError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('$error'),
    backgroundColor: AppTheme.rose500,
  ));
}
