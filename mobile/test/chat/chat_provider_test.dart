import 'package:flutter_test/flutter_test.dart';
import 'package:task_management_system/models/chat.dart';
import 'package:task_management_system/providers/chat_messages.dart';
import 'package:task_management_system/providers/chat_provider.dart';
import 'package:task_management_system/services/chat_service.dart';

import 'fake_chat_service.dart';

void main() {
  late FakeChatService service;

  setUp(() => chatService = service = FakeChatService());
  tearDown(() => chatService = null);

  group('ChatProvider', () {
    late ChatProvider chat;

    setUp(() {
      chat = ChatProvider()..start();
    });
    tearDown(() => chat.dispose());

    Future<void> signIn(ChatPerson person, List<ChatRoom> rooms) async {
      service.me.add(person);
      await pumpEventQueue();
      service.rooms(person).add(rooms);
      await pumpEventQueue();
    }

    test('chat mới nhất lên đầu, chat riêng chưa có tin thì ẩn', () async {
      await signIn(an, [
        projectRoom(last: msg('1', binh, 'Cũ')),
        directRoom(an, sep, last: msg('2', sep, 'Mới', minute: 5)),
        directRoom(an, binh),
      ]);

      expect(chat.rooms.map((r) => r.id), ['dm_an_sep', 'project_10']);
      expect(chat.roomById('dm_an_binh'), isNotNull);
    });

    test('chưa đọc: chỉ tính tin người khác gửi sau mốc đã đọc', () async {
      final fromOther = projectRoom(last: msg('1', binh, 'Chào', minute: 5));
      await signIn(an, [
        fromOther,
        directRoom(an, sep, last: msg('2', an, 'Mình gửi')),
      ]);
      expect(chat.unreadCount, 1);

      service.marks.add({'project_10': noon.add(const Duration(minutes: 6))});
      await pumpEventQueue();
      expect(chat.unreadCount, 0);

      service
          .rooms(an)
          .add([projectRoom(last: msg('3', binh, 'Nữa', minute: 9))]);
      await pumpEventQueue();
      expect(chat.unreadCount, 1);
    });

    test('đang mở chat thì tin tới không tính chưa đọc, rời đi mới ghi mốc',
        () async {
      final room = projectRoom(last: msg('1', binh, 'Chào'));
      await signIn(an, [room]);

      chat.enterRoom(room);
      expect(service.markedRead, ['project_10']);

      final later = DateTime.now().add(const Duration(minutes: 1));
      service.rooms(an).add([
        projectRoom(
            last: msg('2', binh, 'Nữa',
                minute: later.difference(noon).inMinutes + 1)),
      ]);
      await pumpEventQueue();
      expect(chat.unreadCount, 0);
      expect(service.markedRead, hasLength(1));

      chat.leaveRoom('project_10');
      expect(service.markedRead, hasLength(2));
    });

    test('vai trò đổi thì nghe lại danh sách theo vai trò mới', () async {
      await signIn(
          sep, [projectRoom(), directRoom(an, sep, last: msg('1', an, 'Dạ'))]);
      expect(chat.rooms, hasLength(2));

      const demoted = an;
      await signIn(demoted, [directRoom(an, sep, last: msg('1', an, 'Dạ'))]);
      expect(chat.rooms.map((r) => r.id), ['dm_an_sep']);
      expect(service.rooms(sep).hasListener, isFalse);
    });

    test('đăng xuất thì xoá sạch và ngừng nghe', () async {
      await signIn(an, [projectRoom(last: msg('1', binh, 'Chào'))]);
      chat.stop();
      expect(chat.rooms, isEmpty);
      expect(chat.unreadCount, 0);
      expect(service.rooms(an).hasListener, isFalse);
      expect(service.me.hasListener, isFalse);
    });

    test('quản lý vào chat dự án lần đầu thì để lại tên', () async {
      const other = ChatPerson(uid: 'sep2', name: 'Sếp Hai', isManager: true);
      await signIn(other, <ChatRoom>[]);
      chat.enterRoom(projectRoom());
      expect(service.namesShown, ['project_10']);
    });
  });

  group('ChatMessages', () {
    late ChatMessages messages;

    setUp(() => messages = ChatMessages(service, 'r'));
    tearDown(() => messages.dispose());

    Future<void> receive(List<ChatMessage> list) async {
      service.messages('r').add(list);
      await pumpEventQueue();
    }

    List<ChatMessage> page(int from) => [
          for (var i = from; i < from + kChatPageSize; i++)
            msg('$i', an, 'Tin $i', minute: i),
        ];
    List<String> ids() => messages.all.map((m) => m.id).toList();

    test('tin đang gửi nằm cuối, gửi xong không bị lặp', () async {
      await receive([msg('1', an, 'A')]);
      await receive([msg('1', an, 'A'), msg('2', an, 'B', pending: true)]);
      expect(messages.all.last.pending, isTrue);
      await receive([msg('1', an, 'A'), msg('2', an, 'B', minute: 1)]);
      expect(ids(), ['1', '2']);
      expect(messages.all.last.pending, isFalse);
    });

    test('tin bị từ chối thì biến mất', () async {
      await receive([msg('1', an, 'A'), msg('2', an, 'B', pending: true)]);
      await receive([msg('1', an, 'A')]);
      expect(ids(), ['1']);
    });

    test('tin trôi khỏi trang đang nghe vẫn được giữ', () async {
      await receive(page(100));
      await receive(page(101));
      expect(messages.all, hasLength(kChatPageSize + 1));
      expect(ids().first, '100');
    });

    test('cuộn lên tải trang cũ một lần, hết thì thôi', () async {
      await receive(page(100));
      expect(messages.hasOlder, isTrue);
      service.older = [msg('99', an, 'Cũ', minute: 99)];
      await Future.wait([messages.loadOlder(), messages.loadOlder()]);
      expect(service.olderRequests, ['100']);
      expect(ids().first, '99');
      expect(messages.hasOlder, isFalse);
    });

    test('chưa đủ một trang thì không hỏi tin cũ', () async {
      await receive([msg('1', an, 'A')]);
      await messages.loadOlder();
      expect(service.olderRequests, isEmpty);
    });

    test('mất mạng lâu, tin mới hơn một trang: không để hổng ở giữa', () async {
      await receive(page(0));
      await receive(page(500));
      expect(ids().first, '500');
      expect(messages.hasOlder, isTrue);
    });
  });
}
