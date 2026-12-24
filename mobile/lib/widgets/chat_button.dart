import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../providers/chat_provider.dart';
import '../screens/chats_screen.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';

/// Nút mở chat trên thanh tiêu đề, kèm số chat chưa đọc. Nút sống cùng màn Tổng
/// quan nên cũng là nơi bắt đầu và ngừng nghe danh sách chat theo phiên đăng nhập.
class ChatButton extends StatefulWidget {
  const ChatButton({super.key});

  @override
  State<ChatButton> createState() => _ChatButtonState();
}

class _ChatButtonState extends State<ChatButton> {
  late final ChatProvider _chat;

  @override
  void initState() {
    super.initState();
    _chat = context.read<ChatProvider>()..start();
  }

  @override
  void dispose() {
    _chat.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (chatService == null) return const SizedBox.shrink();
    final unread = context.select<ChatProvider, int>((c) => c.unreadCount);
    return IconButton(
      tooltip: unread == 0
          ? context.tr('Tin nhắn')
          : context.tr('Tin nhắn ({count} chat chưa đọc)', {'count': unread}),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        backgroundColor: AppTheme.rose500,
        child: const Icon(Icons.chat_bubble_outline_rounded,
            color: AppTheme.brand600),
      ),
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const ChatsScreen()),
      ),
    );
  }
}
