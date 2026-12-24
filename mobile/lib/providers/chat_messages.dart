import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../services/chat_service.dart';

/// Tin nhắn của một chat đang mở: nghe [kChatPageSize] tin mới nhất, tin cũ hơn
/// chỉ tải khi cuộn lên.
class ChatMessages extends ChangeNotifier {
  final ChatService _service;
  final String roomId;

  final _confirmed = <String, ChatMessage>{};
  List<ChatMessage> _pending = const [];
  List<ChatMessage> _all = const [];
  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasOlder = false;
  String? _error;
  bool _disposed = false;
  late final StreamSubscription<void> _sub;

  ChatMessages(this._service, this.roomId) {
    _sub = _service.watchLatestMessages(roomId).listen(_onLatest,
        onError: (Object e) {
      _loading = false;
      _error = '$e';
      notifyListeners();
    });
  }

  /// Cũ nhất trước, tin đang gửi ở cuối.
  List<ChatMessage> get all => _all;
  bool get loading => _loading;
  bool get loadingOlder => _loadingOlder;
  bool get hasOlder => _hasOlder;
  String? get error => _error;

  void _onLatest(List<ChatMessage> latest) {
    final arrived = latest.where((m) => !m.pending).toList();
    final full = latest.length >= kChatPageSize;
    // Mất mạng lâu, có hơn một trang tin mới: giữa tin cũ đang giữ và trang này
    // có khoảng trống, nên bỏ phần cũ để cuộn lên tải lại cho liền mạch.
    final gap = full && !arrived.any((m) => _confirmed.containsKey(m.id));
    if (gap) {
      _confirmed.clear();
      _hasOlder = true;
    }
    for (final m in arrived) {
      _confirmed[m.id] = m;
    }
    _pending = latest.where((m) => m.pending).toList();
    _loading = false;
    _error = null;
    _rebuild();
  }

  void _rebuild() {
    _all = [
      ..._confirmed.values.toList()
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt)),
      ..._pending,
    ];
    notifyListeners();
  }

  Future<void> loadOlder() async {
    if (_loadingOlder || !_hasOlder || _all.isEmpty) return;
    _loadingOlder = true;
    notifyListeners();
    try {
      final older = await _service.loadOlderMessages(roomId, _all.first.id);
      if (_disposed) return;
      _hasOlder = older.length >= kChatPageSize;
      for (final m in older) {
        _confirmed[m.id] = m;
      }
    } catch (_) {
      // Giữ nguyên _hasOlder để lần cuộn sau thử lại.
    }
    if (_disposed) return;
    _loadingOlder = false;
    _rebuild();
  }

  Future<void> send(String text) => _service.send(roomId, text);

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    super.dispose();
  }
}
