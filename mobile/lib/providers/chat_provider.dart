import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../services/chat_service.dart';

/// Danh sách chat của tài khoản đang đăng nhập và chat nào có tin chưa đọc.
class ChatProvider extends ChangeNotifier {
  ChatPerson? _me;
  List<ChatRoom> _rooms = const [];
  Map<String, DateTime> _marks = const {};
  bool _loading = true;
  String? _error;
  String? _openRoomId;

  StreamSubscription<void>? _meSub;
  StreamSubscription<void>? _roomsSub;
  StreamSubscription<void>? _marksSub;

  ChatPerson? get me => _me;
  bool get loading => _loading;
  String? get error => _error;

  /// Mới nhất lên đầu. Chat riêng chưa ai nhắn gì thì chưa hiện.
  List<ChatRoom> get rooms => _rooms;

  int get unreadCount => _rooms.where(isUnread).length;

  bool isUnread(ChatRoom room) {
    final last = room.lastMessage;
    if (last == null || last.senderUid == _me?.uid || room.id == _openRoomId) {
      return false;
    }
    final mark = _marks[room.id];
    return mark == null || last.sentAt.isAfter(mark);
  }

  /// null khi mình không còn trong chat đó.
  ChatRoom? roomById(String id) => _byId[id];
  Map<String, ChatRoom> _byId = const {};

  void start() {
    final service = chatService;
    if (service == null) return;
    stop();
    _meSub = service.watchMe().listen((me) {
      _me = me;
      _watchRooms(service, me);
    }, onError: _fail);
    _marksSub = service.watchReadMarks().listen((marks) {
      _marks = marks;
      notifyListeners();
    }, onError: _fail);
  }

  /// Gọi lại mỗi khi vai trò đổi: quản lý và nhân viên thấy danh sách khác nhau.
  void _watchRooms(ChatService service, ChatPerson me) {
    _roomsSub?.cancel();
    _roomsSub = service.watchRooms(me).listen((rooms) {
      _byId = {for (final room in rooms) room.id: room};
      _rooms = rooms.where((r) => !r.isDirect || r.lastMessage != null).toList()
        ..sort(_newestFirst);
      _loading = false;
      _error = null;
      notifyListeners();
    }, onError: _fail);
  }

  static int _newestFirst(ChatRoom a, ChatRoom b) {
    final (x, y) = (a.lastMessage?.sentAt, b.lastMessage?.sentAt);
    if (x != null && y != null) return y.compareTo(x);
    if (x == null && y == null) return a.id.compareTo(b.id);
    return x == null ? 1 : -1;
  }

  void _fail(Object e) {
    _loading = false;
    _error = '$e';
    notifyListeners();
  }

  void stop() {
    _meSub?.cancel();
    _roomsSub?.cancel();
    _marksSub?.cancel();
    _me = null;
    _rooms = const [];
    _byId = const {};
    _marks = const {};
    _loading = true;
    _error = null;
    _openRoomId = null;
  }

  void enterRoom(ChatRoom room) {
    if (isUnread(room)) _markRead(room.id);
    _openRoomId = room.id;
    final me = _me;
    if (me != null &&
        me.isManager &&
        !room.isDirect &&
        !room.people.containsKey(me.uid)) {
      chatService?.showMyName(room.id).catchError((_) {});
    }
  }

  /// Tin tới trong lúc đang mở chat được đánh dấu một lần khi rời đi, thay vì
  /// tốn một lượt ghi cho mỗi tin.
  void leaveRoom(String roomId) {
    if (_openRoomId != roomId) return;
    _openRoomId = null;
    final room = _byId[roomId];
    if (room != null && isUnread(room)) _markRead(roomId);
  }

  void _markRead(String roomId) {
    _marks = {..._marks, roomId: DateTime.now()};
    chatService?.markRead(roomId).catchError((_) {});
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
