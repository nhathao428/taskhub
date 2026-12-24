import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/chat.dart';
import '../providers/chat_messages.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_layout.dart';
import '../widgets/loading_widget.dart';
import 'chat_members_screen.dart';
import 'chats_screen.dart';

class ChatRoomScreen extends StatefulWidget {
  final ChatRoom room;
  const ChatRoomScreen({super.key, required this.room});

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  late final ChatProvider _chat;
  late final ChatMessages _messages;
  final _input = TextEditingController();

  /// Chat vừa tạo có thể chưa kịp về danh sách; chỉ coi là bị đưa ra ngoài khi
  /// đã từng thấy nó ở đó.
  bool _listed = false;

  /// Bị đưa ra thì luồng tin nhắn đã đóng, nên giữ khoá tới khi mở lại màn này.
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    _chat = context.read<ChatProvider>()..enterRoom(widget.room);
    _messages = ChatMessages(chatService!, widget.room.id);
  }

  @override
  void dispose() {
    _chat.leaveRoom(widget.room.id);
    _messages.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    try {
      await _messages.send(text);
    } catch (e) {
      if (!mounted) return;
      if (_input.text.isEmpty) _input.text = text;
      showChatError(context, e);
    }
  }

  bool _onScroll(ScrollMetrics metrics) {
    if (metrics.extentAfter < 300 && _messages.hasOlder) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _messages.loadOlder();
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final me = chat.me;
    final live = chat.roomById(widget.room.id);
    if (live != null) _listed = true;
    if (_listed && live == null) _removed = true;
    final room = live ?? widget.room;
    final title = me == null ? '' : room.titleFor(me.uid);

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            room.isDirect
                ? ChatAvatar(name: title, size: 36)
                : const ChatAvatar.project(size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16),
                  ),
                  Text(
                    room.isDirect
                        ? context.tr('Chat riêng')
                        : context.tr('{count} thành viên',
                            {'count': room.memberUids.length}),
                    style: const TextStyle(
                      color: AppTheme.slate500,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!room.isDirect && !_removed)
            IconButton(
              tooltip: context.tr('Thành viên'),
              icon: const Icon(Icons.group_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => ChatMembersScreen(room: room)),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: me == null || _removed
          ? ChatNotice(
              icon: Icons.lock_outline_rounded,
              text: context.tr('Bạn không còn trong chat này'),
            )
          : Column(
              children: [
                Expanded(
                  child: ChatPane(
                    child: ListenableBuilder(
                      listenable: _messages,
                      builder: (context, _) => _list(context, room, me),
                    ),
                  ),
                ),
                _Composer(controller: _input, onSend: _send),
              ],
            ),
    );
  }

  Widget _list(BuildContext context, ChatRoom room, ChatPerson me) {
    final messages = _messages.all;
    if (_messages.error != null && messages.isEmpty) {
      return ChatNotice(
          icon: Icons.error_outline_rounded, text: _messages.error!);
    }
    if (_messages.loading) return const LoadingWidget();
    if (messages.isEmpty) {
      return ChatNotice(
        icon: Icons.waving_hand_outlined,
        text: context.tr('Hãy gửi tin nhắn đầu tiên'),
      );
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onScroll(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _onScroll(n.metrics),
        child: ListView.builder(
          reverse: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          itemCount: messages.length + (_messages.loadingOlder ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == messages.length) {
              return const Padding(
                padding: EdgeInsets.all(12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final index = messages.length - 1 - i;
            final message = messages[index];
            final previous = index == 0 ? null : messages[index - 1];
            final newDay = previous == null ||
                !DateUtils.isSameDay(previous.sentAt, message.sentAt);
            final startsGroup = newDay ||
                previous.senderUid != message.senderUid ||
                message.sentAt.difference(previous.sentAt).inMinutes >= 5;
            return Column(
              key: ValueKey(message.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (newDay) _DayLabel(chatDay(context, message.sentAt)),
                _Bubble(
                  message: message,
                  mine: message.senderUid == me.uid,
                  startsGroup: startsGroup,
                  showSender: !room.isDirect,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DayLabel extends StatelessWidget {
  final String text;
  const _DayLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.slate500,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool mine;
  final bool startsGroup;
  final bool showSender;
  const _Bubble({
    required this.message,
    required this.mine,
    required this.startsGroup,
    required this.showSender,
  });

  static const _avatarSize = 30.0;

  @override
  Widget build(BuildContext context) {
    final withAvatar = showSender && !mine;
    final faded =
        mine ? Colors.white.withValues(alpha: 0.8) : AppTheme.slate500;
    final bubble = Material(
      color: mine ? AppTheme.brand600 : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side:
            mine ? BorderSide.none : const BorderSide(color: AppTheme.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: message.text));
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.trOnce('Đã chép tin nhắn'))));
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (withAvatar && startsGroup)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    message.senderName,
                    style: const TextStyle(
                      color: AppTheme.brand600,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Text(
                    message.text,
                    style: TextStyle(
                      color: mine ? Colors.white : AppTheme.slate900,
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                  message.pending
                      ? Icon(Icons.schedule_rounded,
                          size: 13,
                          color: faded,
                          semanticLabel: context.tr('Đang gửi'))
                      : Text(
                          chatClock(message.sentAt),
                          style: TextStyle(color: faded, fontSize: 11),
                        ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: startsGroup ? 10 : 3),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          mainAxisAlignment:
              mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (withAvatar) ...[
              startsGroup
                  ? ChatAvatar(name: message.senderName, size: _avatarSize)
                  : const SizedBox(width: _avatarSize),
              const SizedBox(width: 8),
            ],
            ConstrainedBox(
              constraints:
                  BoxConstraints(maxWidth: constraints.maxWidth * 0.78),
              child: bubble,
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  const _Composer({required this.controller, required this.onSend});

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 500;
    return Material(
      color: Colors.white,
      shape: const Border(top: BorderSide(color: AppTheme.slate200)),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kChatMaxWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: short ? 2 : 5,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(kChatMaxLength),
                      ],
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: context.tr('Nhập tin nhắn'),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder(
                    valueListenable: controller,
                    builder: (context, value, _) => IconButton.filled(
                      tooltip: context.tr('Gửi'),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.brand600,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppTheme.slate200,
                        disabledForegroundColor: AppTheme.slate400,
                        fixedSize: const Size(46, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: value.text.trim().isEmpty ? null : onSend,
                      icon: const Icon(Icons.send_rounded, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
