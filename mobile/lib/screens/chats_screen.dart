import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/chat.dart';
import '../providers/chat_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_layout.dart';
import '../widgets/loading_widget.dart';
import 'chat_room_screen.dart';
import 'new_chat_screen.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final me = chat.me;

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(title: Text(context.tr('Tin nhắn'))),
      floatingActionButton: me == null
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab-chat',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const NewChatScreen()),
              ),
              icon: const Icon(Icons.edit_outlined),
              label: Text(context.tr('Tin nhắn mới')),
            ),
      body: ChatPane(
        child: chat.error != null
            ? ChatNotice(icon: Icons.error_outline_rounded, text: chat.error!)
            : chat.loading || me == null
                ? const LoadingWidget()
                : chat.rooms.isEmpty
                    ? ChatNotice(
                        icon: Icons.forum_outlined,
                        text: context.tr(
                            'Chưa có tin nhắn nào. Bấm nút bên dưới để bắt đầu.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: chat.rooms.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _RoomTile(
                          room: chat.rooms[i],
                          me: me,
                          unread: chat.isUnread(chat.rooms[i]),
                        ),
                      ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  final ChatRoom room;
  final ChatPerson me;
  final bool unread;
  const _RoomTile({required this.room, required this.me, required this.unread});

  String _preview(BuildContext context) {
    final last = room.lastMessage;
    if (last == null) return context.tr('Chưa có tin nhắn nào');
    final text = last.text.replaceAll(RegExp(r'\s+'), ' ');
    if (last.senderUid == me.uid) {
      return context.tr('Bạn: {text}', {'text': text});
    }
    return room.isDirect ? text : '${last.senderName}: $text';
  }

  @override
  Widget build(BuildContext context) {
    final title = room.titleFor(me.uid);
    final last = room.lastMessage;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => ChatRoomScreen(room: room)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              room.isDirect
                  ? ChatAvatar(name: title)
                  : const ChatAvatar.project(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.slate900,
                        fontSize: 15,
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _preview(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unread ? AppTheme.slate900 : AppTheme.slate500,
                        fontSize: 13,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    last == null ? '' : chatListTime(context, last.sentAt),
                    style: TextStyle(
                      color: unread ? AppTheme.brand600 : AppTheme.slate500,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: unread ? AppTheme.brand600 : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String chatClock(DateTime at) => '${_two(at.hour)}:${_two(at.minute)}';

/// Hôm nay, Hôm qua, hoặc ngày/tháng (kèm năm nếu khác năm nay).
String chatDay(BuildContext context, DateTime at) {
  final now = DateTime.now();
  final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(at.year, at.month, at.day))
      .inDays;
  if (days <= 0) return context.tr('Hôm nay');
  if (days == 1) return context.tr('Hôm qua');
  final date = '${_two(at.day)}/${_two(at.month)}';
  return at.year == now.year ? date : '$date/${at.year}';
}

String chatListTime(BuildContext context, DateTime at) {
  final now = DateTime.now();
  final today =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return today ? chatClock(at) : chatDay(context, at);
}
