import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/chat.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_layout.dart';
import '../widgets/loading_widget.dart';
import 'new_chat_screen.dart';

/// Quản lý thêm bớt thành viên chat dự án, nhân viên chỉ xem.
class ChatMembersScreen extends StatefulWidget {
  final ChatRoom room;
  const ChatMembersScreen({super.key, required this.room});

  @override
  State<ChatMembersScreen> createState() => _ChatMembersScreenState();
}

class _ChatMembersScreenState extends State<ChatMembersScreen> {
  List<ChatPerson>? _everyone;
  Object? _error;
  String _query = '';
  final _saving = <String>{};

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

  Future<void> _toggle(ChatPerson person, bool isMember) async {
    setState(() => _saving.add(person.uid));
    try {
      await chatService!.setMember(widget.room.id, person, isMember);
    } catch (e) {
      if (mounted) showChatError(context, e);
    } finally {
      if (mounted) setState(() => _saving.remove(person.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final room = chat.roomById(widget.room.id) ?? widget.room;
    final canEdit = chat.me?.isManager ?? false;

    final Widget body;
    if (!canEdit) {
      body = _list([
        for (final e in room.people.entries)
          ChatPickTile(
            avatar: ChatAvatar(name: e.value, size: 40),
            title: e.value,
            subtitle:
                room.memberUids.contains(e.key) ? null : context.tr('Quản lý'),
          ),
      ]);
    } else if (_error != null) {
      body = ChatNotice(icon: Icons.error_outline_rounded, text: '$_error');
    } else if (_everyone == null) {
      body = const LoadingWidget();
    } else {
      final rows = [
        for (final p in _everyone!)
          if ((!p.isManager || room.memberUids.contains(p.uid)) &&
              p.name.toLowerCase().contains(_query.trim().toLowerCase()))
            _memberRow(p, room.memberUids.contains(p.uid)),
      ];
      body = Column(
        children: [
          ChatSearchField(onChanged: (v) => setState(() => _query = v)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              context.tr(
                  'Quản lý nào cũng vào được chat dự án mà không cần thêm.'),
              style: const TextStyle(color: AppTheme.slate500, fontSize: 13),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? ChatNotice(
                    icon: Icons.group_off_outlined,
                    text: context.tr(_query.isEmpty
                        ? 'Chưa có nhân viên nào'
                        : 'Không tìm thấy ai'))
                : _list(rows),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(title: Text(context.tr('Thành viên'))),
      body: ChatPane(child: body),
    );
  }

  Widget _list(List<Widget> rows) => ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: rows.length,
        itemBuilder: (_, i) => rows[i],
      );

  Widget _memberRow(ChatPerson person, bool isMember) {
    final saving = _saving.contains(person.uid);
    void toggle() => _toggle(person, !isMember);
    return ChatPickTile(
      avatar: ChatAvatar(name: person.name, size: 40),
      title: person.name,
      trailing: Checkbox(
        value: isMember,
        activeColor: AppTheme.brand600,
        onChanged: saving ? null : (_) => toggle(),
      ),
      onTap: saving ? null : toggle,
    );
  }
}
