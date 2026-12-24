import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../models/chat.dart';
import '../../models/project.dart';
import '../api_service.dart' show ApiException;
import '../chat_service.dart';
import 'firebase_data_source.dart';

typedef _Json = Map<String, dynamic>;

/// `chats/{id}` giữ thông tin chat và tin cuối, `chats/{id}/messages` giữ nội
/// dung, `chatReads/{uid}` giữ mốc đã đọc của riêng từng người. Ai được vào chat
/// nào do `firestore.rules` quyết định.
class FirebaseChatService implements ChatService {
  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;

  ChatPerson? _me;

  FirebaseChatService({fb.FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? fb.FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<_Json> get _chats => _db.collection('chats');
  CollectionReference<_Json> _messages(String roomId) =>
      _chats.doc(roomId).collection('messages');

  String get _uid => _auth.currentUser!.uid;

  @override
  Stream<ChatPerson> watchMe() => _db
      .collection('users')
      .doc(_uid)
      .snapshots()
      .where((doc) => doc.exists)
      .map((doc) => _me = _person(doc))
      .distinct((a, b) => a.isManager == b.isManager && a.name == b.name)
      .handleError(_rethrow);

  @override
  Stream<List<ChatRoom>> watchRooms(ChatPerson me) {
    final mine = _chats.where('memberUids', arrayContains: me.uid);
    if (!me.isManager) {
      return _confirmed(mine).map((s) => s.docs.map(_room).toList());
    }
    return _merge([mine, _chats.where('type', isEqualTo: 'project')]);
  }

  static Stream<List<ChatRoom>> _merge(List<Query<_Json>> queries) {
    final results = List<List<ChatRoom>?>.filled(queries.length, null);
    final subs = <StreamSubscription<void>>[];
    late final StreamController<List<ChatRoom>> out;
    out = StreamController(
      onListen: () {
        for (var i = 0; i < queries.length; i++) {
          subs.add(_confirmed(queries[i]).listen((snapshot) {
            results[i] = snapshot.docs.map(_room).toList();
            if (results.contains(null)) return;
            out.add({
              for (final list in results)
                for (final room in list!) room.id: room,
            }.values.toList());
          }, onError: out.addError));
        }
      },
      onCancel: () => Future.wait(subs.map((s) => s.cancel())),
    );
    return out.stream;
  }

  @override
  Stream<Map<String, DateTime>> watchReadMarks() => _db
      .collection('chatReads')
      .doc(_uid)
      .snapshots()
      .map((doc) => {
            for (final e in _map(doc.data()?['marks']).entries)
              e.key: _time(e.value),
          })
      .handleError(_rethrow);

  @override
  Future<void> markRead(String roomId) =>
      _guard(() => _db.collection('chatReads').doc(_uid).set({
            'marks': {roomId: FieldValue.serverTimestamp()},
          }, SetOptions(merge: true)));

  @override
  Stream<List<ChatMessage>> watchLatestMessages(String roomId) =>
      _confirmed(_page(roomId)).map(_oldestFirst);

  @override
  Future<List<ChatMessage>> loadOlderMessages(String roomId, String beforeId) =>
      _guard(() async {
        final before = await _messages(roomId).doc(beforeId).get();
        final page = await _page(roomId)
            .startAfterDocument(before)
            .get()
            .timeout(_timeout);
        return _oldestFirst(page);
      });

  Query<_Json> _page(String roomId) => _messages(roomId)
      .orderBy('sentAt', descending: true)
      .limit(kChatPageSize);

  @override
  Future<void> send(String roomId, String text) => _guard(() {
        final ref = _messages(roomId).doc();
        final message = {
          'text': text,
          'senderUid': _uid,
          'senderName': _requireMe().name,
          'sentAt': FieldValue.serverTimestamp(),
        };
        return (_db.batch()
              ..set(ref, message)
              ..update(_chats.doc(roomId), {
                'lastMessage': {...message, 'id': ref.id},
              }))
            .commit();
      });

  @override
  Future<List<ChatPerson>> loadPeople() => _guard(() async {
        final users = await _db.collection('users').get().timeout(_timeout);
        return users.docs.map(_person).toList()
          ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      });

  @override
  Future<ChatRoom> openDirect(ChatPerson other, {String? viaRoomId}) =>
      _guard(() {
        final me = _requireMe();
        return _createOrGet(ChatRoom.directRoomId(me.uid, other.uid), {
          'type': 'direct',
          'projectId': null,
          'projectName': null,
          'memberUids': [me.uid, other.uid]..sort(),
          'people': {me.uid: me.name, other.uid: other.name},
          'viaChatId': viaRoomId,
        });
      });

  /// Thành viên ban đầu là người đang được giao việc trong dự án và người cùng
  /// nhóm với dự án; sau đó quản lý tự thêm bớt.
  @override
  Future<ChatRoom> openProject(Project project) => _guard(() async {
        final me = _requireMe();
        final id = ChatRoom.projectRoomId(project.projectId);
        final existing = await _chats
            .where('type', isEqualTo: 'project')
            .where('projectId', isEqualTo: project.projectId)
            .get()
            .timeout(_timeout);
        if (existing.docs.isNotEmpty) return _room(existing.docs.first);

        final projectDoc =
            await _db.collection('projects').doc('${project.projectId}').get();
        final group = projectDoc.data()?['group'] as String?;
        final tasks = await _db
            .collection('tasks')
            .where('projectId', isEqualTo: project.projectId)
            .get();
        final sameGroup = group == null || group.isEmpty
            ? null
            : await _db
                .collection('employees')
                .where('group', isEqualTo: group)
                .get();
        final uids = <Object?>{
          for (final t in tasks.docs) t.data()['assignedToUid'],
          for (final e in sameGroup?.docs ?? const []) e.data()['uid'],
        };
        final members = (await loadPeople())
            .where((p) => !p.isManager && uids.contains(p.uid));
        return _createOrGet(id, {
          'type': 'project',
          'projectId': project.projectId,
          'projectName': projectDoc.data()?['name'],
          'memberUids': [for (final p in members) p.uid],
          'people': {
            me.uid: me.name,
            for (final p in members) p.uid: p.name,
          },
          'viaChatId': null,
        });
      });

  @override
  Future<void> setMember(String roomId, ChatPerson person, bool isMember) =>
      _guard(() => _chats.doc(roomId).update({
            'memberUids': isMember
                ? FieldValue.arrayUnion([person.uid])
                : FieldValue.arrayRemove([person.uid]),
            FieldPath(['people', person.uid]):
                isMember ? person.name : FieldValue.delete(),
          }).timeout(_timeout));

  @override
  Future<void> showMyName(String roomId) => _guard(() {
        final me = _requireMe();
        return _chats.doc(roomId).update({
          FieldPath(['people', me.uid]): me.name,
        }).timeout(_timeout);
      });

  /// Luật không cho đọc chat chưa tồn tại, nên thử tạo trước: bị từ chối thì có
  /// thể người kia vừa tạo xong, lúc đó đọc lại là được.
  Future<ChatRoom> _createOrGet(String id, _Json data) async {
    final ref = _chats.doc(id);
    try {
      await ref.set({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': null,
      }).timeout(_timeout);
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    return _room(await ref.get());
  }

  ChatPerson _requireMe() =>
      _me ?? (throw ApiException('Bạn chưa đăng nhập.', 401));

  static ChatPerson _person(DocumentSnapshot<_Json> doc) => ChatPerson(
        uid: doc.id,
        name: doc.data()!['employeeName'] as String? ?? '',
        isManager: const ['MANAGER', 'ADMIN'].contains(doc.data()!['role']),
      );

  static ChatRoom _room(DocumentSnapshot<_Json> doc) {
    final d = doc.data()!;
    final last = d['lastMessage'];
    return ChatRoom(
      id: doc.id,
      isDirect: d['type'] == 'direct',
      projectId: d['projectId'] as int?,
      projectName: d['projectName'] as String?,
      memberUids: List<String>.from(d['memberUids'] as List),
      people: Map<String, String>.from(d['people'] as Map),
      lastMessage: last == null ? null : _message(_map(last)),
    );
  }

  static ChatMessage _message(_Json d, {String? id, bool pending = false}) =>
      ChatMessage(
        id: id ?? d['id'] as String,
        text: d['text'] as String,
        senderUid: d['senderUid'] as String,
        senderName: d['senderName'] as String,
        sentAt: _time(d['sentAt']),
        pending: pending,
      );

  static List<ChatMessage> _oldestFirst(QuerySnapshot<_Json> page) => [
        for (final doc in page.docs.reversed)
          _message(doc.data(),
              id: doc.id, pending: doc.metadata.hasPendingWrites),
      ];

  static _Json _map(Object? value) =>
      value == null ? const {} : Map<String, dynamic>.from(value as Map);

  /// Giờ server còn null khi lệnh ghi chưa được xác nhận.
  static DateTime _time(Object? value) =>
      (value as Timestamp?)?.toDate() ?? DateTime.now();

  static const _timeout = Duration(seconds: 15);

  /// Chờ kết quả đầu tiên từ server để không hiện nhầm "chưa có tin nhắn" lúc
  /// mất mạng; từ đó trở đi nhận cả bản trên máy để tin vừa gửi hiện ra ngay.
  static Stream<QuerySnapshot<_Json>> _confirmed(Query<_Json> query) {
    var confirmed = false;
    return query
        .snapshots(includeMetadataChanges: true)
        .where((s) => confirmed = confirmed || !s.metadata.isFromCache)
        .handleError(_rethrow);
  }

  static Never _rethrow(Object e) => throw FirebaseDataSource.translateError(e);

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      throw FirebaseDataSource.translateError(e);
    }
  }
}
