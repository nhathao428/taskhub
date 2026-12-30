import 'dart:async';

import 'package:task_management_system/models/chat.dart';
import 'package:task_management_system/models/project.dart';
import 'package:task_management_system/services/chat_service.dart';

const an = ChatPerson(uid: 'an', name: 'Nguyễn Văn An');
const binh = ChatPerson(uid: 'binh', name: 'Trần Thị Bình');
const sep = ChatPerson(uid: 'sep', name: 'Lê Quốc Quản', isManager: true);

final noon = DateTime(2026, 12, 24, 12);

ChatMessage msg(String id, ChatPerson from, String text,
        {int minute = 0, bool pending = false}) =>
    ChatMessage(
      id: id,
      text: text,
      senderUid: from.uid,
      senderName: from.name,
      sentAt: noon.add(Duration(minutes: minute)),
      pending: pending,
    );

ChatRoom projectRoom(
        {ChatMessage? last, List<ChatPerson> members = const [an, binh]}) =>
    ChatRoom(
      id: 'project_10',
      isDirect: false,
      projectId: 10,
      projectName: 'Ứng dụng bán hàng',
      memberUids: [for (final p in members) p.uid],
      people: {
        for (final p in [...members, sep]) p.uid: p.name
      },
      lastMessage: last,
    );

ChatRoom directRoom(ChatPerson a, ChatPerson b, {ChatMessage? last}) =>
    ChatRoom(
      id: ChatRoom.directRoomId(a.uid, b.uid),
      isDirect: true,
      memberUids: [a.uid, b.uid]..sort(),
      people: {a.uid: a.name, b.uid: b.name},
      lastMessage: last,
    );

class FakeChatService implements ChatService {
  final me = StreamController<ChatPerson>.broadcast();
  final marks = StreamController<Map<String, DateTime>>.broadcast();
  final roomsFor = <ChatPerson, StreamController<List<ChatRoom>>>{};
  final latest = <String, StreamController<List<ChatMessage>>>{};

  final sent = <String>[];
  final markedRead = <String>[];
  final openedVia = <String, String?>{};
  final memberChanges = <String>[];
  final namesShown = <String>[];
  final olderRequests = <String>[];
  List<ChatMessage> older = const [];
  List<ChatPerson> people = const [an, binh, sep];
  Object? sendError;

  StreamController<List<ChatRoom>> rooms(ChatPerson p) =>
      roomsFor.putIfAbsent(p, StreamController.broadcast);
  StreamController<List<ChatMessage>> messages(String roomId) =>
      latest.putIfAbsent(roomId, StreamController.broadcast);

  @override
  Stream<ChatPerson> watchMe() => me.stream;
  @override
  Stream<List<ChatRoom>> watchRooms(ChatPerson me) => rooms(me).stream;
  @override
  Stream<Map<String, DateTime>> watchReadMarks() => marks.stream;
  @override
  Future<void> markRead(String roomId) async => markedRead.add(roomId);
  @override
  Stream<List<ChatMessage>> watchLatestMessages(String roomId) =>
      messages(roomId).stream;
  @override
  Future<List<ChatMessage>> loadOlderMessages(
      String roomId, String beforeId) async {
    olderRequests.add(beforeId);
    return older;
  }

  @override
  Future<void> send(String roomId, String text) async {
    if (sendError != null) throw sendError!;
    sent.add(text);
  }

  @override
  Future<List<ChatPerson>> loadPeople() async => people;
  @override
  Future<ChatRoom> openDirect(ChatPerson other, {String? viaRoomId}) async {
    openedVia[other.uid] = viaRoomId;
    return directRoom(an, other);
  }

  @override
  Future<ChatRoom> openProject(Project project) async => projectRoom();
  @override
  Future<void> setMember(
          String roomId, ChatPerson person, bool isMember) async =>
      memberChanges.add('${isMember ? '+' : '-'}${person.uid}');
  @override
  Future<void> showMyName(String roomId) async => namesShown.add(roomId);
}
