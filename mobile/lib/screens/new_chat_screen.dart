import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/chat.dart';
import '../models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/data_provider.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_layout.dart';
import '../widgets/loading_widget.dart';
import 'chat_room_screen.dart';

/// Quản lý: mở chat của mọi dự án và nhắn cho bất kỳ ai. Nhân viên: nhắn cho
/// những người cùng chat dự án với mình.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  List<ChatPerson>? _everyone;
  Object? _error;
  String _query = '';
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    if (context.read<ChatProvider>().me?.isManager ?? false) _loadPeople();
  }

  Future<void> _loadPeople() async {
    try {
      final people = await chatService!.loadPeople();
      if (mounted) setState(() => _everyone = people);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Future<ChatRoom> Function() open) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final room = await open();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => ChatRoomScreen(room: room)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _opening = false);
      showChatError(context, e);
    }
  }

  void _openPerson(ChatProvider chat, ChatPerson me, ChatPerson other) {
    final existing = chat.roomById(ChatRoom.directRoomId(me.uid, other.uid));
    _open(() async =>
        existing ??
        await chatService!.openDirect(other,
            viaRoomId: chat.rooms
                .where((r) =>
                    !r.isDirect &&
                    r.memberUids.contains(me.uid) &&
                    r.memberUids.contains(other.uid))
                .firstOrNull
                ?.id));
  }

  void _openProject(ChatProvider chat, Project project) {
    final existing = chat.roomById(ChatRoom.projectRoomId(project.projectId));
    _open(() async => existing ?? await chatService!.openProject(project));
  }

  static List<ChatPerson> _colleagues(ChatProvider chat) => [
        for (final e in {
          for (final room in chat.rooms)
            if (!room.isDirect) ...room.people,
        }.entries)
          ChatPerson(uid: e.key, name: e.value),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  bool _matches(String name) =>
      name.toLowerCase().contains(_query.trim().toLowerCase());

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final me = chat.me;
    final isManager = me?.isManager ?? false;
    final people = isManager ? _everyone : _colleagues(chat);

    final Widget body;
    if (_error != null) {
      body = ChatNotice(icon: Icons.error_outline_rounded, text: '$_error');
    } else if (me == null || people == null || _opening) {
      body = const LoadingWidget();
    } else {
      final others =
          people.where((p) => p.uid != me.uid && _matches(p.name)).toList();
      final projects = isManager
          ? context
              .watch<DataProvider>()
              .projects
              .where((p) => _matches(p.name))
              .toList()
          : const <Project>[];
      body = _query.isEmpty && others.isEmpty && !isManager
          ? ChatNotice(
              icon: Icons.group_off_outlined,
              text: context.tr(
                  'Bạn chưa ở trong chat dự án nào. Nhờ quản lý thêm bạn vào để nhắn cho đồng nghiệp.'),
            )
          : _results(context, chat, me, projects, others);
    }

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(title: Text(context.tr('Tin nhắn mới'))),
      body: ChatPane(child: body),
    );
  }

  Widget _results(BuildContext context, ChatProvider chat, ChatPerson me,
      List<Project> projects, List<ChatPerson> others) {
    final rows = <Widget>[
      if (projects.isNotEmpty) _Heading(context.tr('Chat dự án')),
      for (final p in projects)
        ChatPickTile(
          avatar: const ChatAvatar.project(size: 40),
          title: p.name,
          onTap: () => _openProject(chat, p),
        ),
      if (others.isNotEmpty) _Heading(context.tr('Mọi người')),
      for (final p in others)
        ChatPickTile(
          avatar: ChatAvatar(name: p.name, size: 40),
          title: p.name,
          subtitle: p.isManager ? context.tr('Quản lý') : null,
          onTap: () => _openPerson(chat, me, p),
        ),
    ];
    return Column(
      children: [
        ChatSearchField(onChanged: (v) => setState(() => _query = v)),
        Expanded(
          child: rows.isEmpty
              ? ChatNotice(
                  icon: Icons.search_off_rounded,
                  text: context.tr('Không tìm thấy ai'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[i],
                ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          text,
          style: const TextStyle(
            color: AppTheme.slate500,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class ChatSearchField extends StatelessWidget {
  final ValueChanged<String> onChanged;
  const ChatSearchField({super.key, required this.onChanged});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: TextField(
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: context.tr('Tìm theo tên'),
            fillColor: Colors.white,
            prefixIcon: const Icon(Icons.search_rounded),
            isDense: true,
          ),
        ),
      );
}

class ChatPickTile extends StatelessWidget {
  final Widget avatar;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const ChatPickTile({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        leading: avatar,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppTheme.slate900,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!,
                style:
                    const TextStyle(color: AppTheme.slate500, fontSize: 12.5)),
        trailing: trailing,
        onTap: onTap,
      );
}
