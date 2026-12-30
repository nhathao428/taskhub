import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/i18n/language_provider.dart';
import 'package:task_management_system/models/chat.dart';
import 'package:task_management_system/providers/chat_provider.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/screens/chat_members_screen.dart';
import 'package:task_management_system/screens/chat_room_screen.dart';
import 'package:task_management_system/screens/chats_screen.dart';
import 'package:task_management_system/screens/new_chat_screen.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/chat_service.dart';
import 'package:task_management_system/theme/app_theme.dart';
import 'package:task_management_system/widgets/chat_button.dart';

import 'fake_chat_service.dart';

const portrait = Size(360, 740);
const landscape = Size(740, 360);

void main() {
  late FakeChatService service;

  setUpAll(() async {
    final fonts =
        '${File(Platform.resolvedExecutable).parent.parent.parent.parent.path}/artifacts/material_fonts';
    if (!Directory(fonts).existsSync()) return;
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      roboto.addFont(File('$fonts/Roboto-$weight.ttf')
          .readAsBytes()
          .then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    chatService = service = FakeChatService();
  });
  tearDown(() => chatService = null);

  Future<void> show(WidgetTester tester, Widget home,
      {Size size = portrait,
      ChatPerson me = an,
      List<ChatRoom> rooms = const []}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => DataProvider()),
        ChangeNotifierProvider.value(value: chat),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute<void>(builder: (_) => home)),
            child: const Text('mở'),
          ),
        )),
      ),
    ));
    chat.start();
    service.me.add(me);
    await tester.pump();
    service.rooms(me).add(rooms);
    await tester.pump();
    await tester.tap(find.text('mở'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> receive(WidgetTester tester, List<ChatMessage> list) async {
    service.messages('project_10').add(list);
    await tester.pump();
    await tester.pump();
  }

  final longTalk = [
    msg('1', binh, 'Mọi người ơi, bản thiết kế màn thanh toán xong rồi nhé.'),
    msg('2', binh, 'Ai rảnh xem giúp mình với', minute: 1),
    msg('3', sep,
        'Để anh xem. Chiều nay mình họp nhanh 15 phút, ưu tiên phần giỏ hàng trước rồi tới đơn hàng.',
        minute: 12),
    msg('4', an, 'Dạ vâng', minute: 13),
    msg('5', an, 'Em đang sửa lỗi đăng nhập, khoảng một tiếng nữa em gửi link',
        minute: 13, pending: true),
  ];

  for (final (name, size) in [('dọc', portrait), ('ngang', landscape)]) {
    testWidgets('màn $name: danh sách và khung chat không tràn',
        (tester) async {
      final rooms = [
        projectRoom(last: longTalk[2]),
        directRoom(an, binh, last: msg('9', an, 'Dạ vâng', minute: 3)),
      ];
      await show(tester, const ChatsScreen(), size: size, rooms: rooms);
      expect(find.text('Ứng dụng bán hàng'), findsOneWidget);
      expect(find.text('Bạn: Dạ vâng'), findsOneWidget);

      await tester.tap(find.text('Ứng dụng bán hàng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await receive(tester, longTalk);
      expect(find.text('Dạ vâng'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Đang gửi')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn $name: bàn phím mở vẫn gửi được', (tester) async {
      await show(tester, ChatRoomScreen(room: projectRoom()),
          size: size, rooms: [projectRoom()]);
      await receive(tester, longTalk);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.enterText(
          find.byType(TextField), 'Dòng một\nDòng hai\nDòng ba');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pump();
      expect(service.sent, ['Dòng một\nDòng hai\nDòng ba']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('chỉ gõ khoảng trắng thì không gửi được', (tester) async {
    await show(tester, ChatRoomScreen(room: projectRoom()),
        rooms: [projectRoom()]);
    await receive(tester, longTalk);
    await tester.enterText(find.byType(TextField), '  \n ');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi'));
    expect(service.sent, isEmpty);
  });

  testWidgets('gửi lỗi thì báo và trả lại chữ đã gõ', (tester) async {
    service.sendError =
        ApiException('Bạn không có quyền thực hiện thao tác này.', 403);
    await show(tester, ChatRoomScreen(room: projectRoom()),
        rooms: [projectRoom()]);
    await receive(tester, longTalk);
    await tester.enterText(find.byType(TextField), 'Xin chào');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('không có quyền'), findsOneWidget);
    expect(find.text('Xin chào'), findsOneWidget);
  });

  testWidgets('bị đưa ra khỏi chat đang mở thì ẩn tin và ô nhập',
      (tester) async {
    await show(tester, ChatRoomScreen(room: projectRoom()),
        rooms: [projectRoom()]);
    await receive(tester, longTalk);
    service.rooms(an).add(const []);
    await tester.pump();
    await tester.pump();
    expect(find.text('Bạn không còn trong chat này'), findsOneWidget);
    expect(find.text('Dạ vâng'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('cuộn lên mới tải tin cũ', (tester) async {
    await show(tester, ChatRoomScreen(room: projectRoom()),
        rooms: [projectRoom()]);
    await receive(tester, [
      for (var i = 0; i < kChatPageSize; i++)
        msg('$i', binh, 'Tin số $i', minute: i),
    ]);
    expect(service.olderRequests, isEmpty);
    await tester.fling(find.text('Tin số 29'), const Offset(0, 3000), 4000);
    await tester.pumpAndSettle();
    expect(service.olderRequests, ['0']);
  });

  testWidgets('nhân viên chỉ thấy đồng nghiệp cùng chat dự án', (tester) async {
    await show(tester, const NewChatScreen(), rooms: [projectRoom()]);
    expect(find.text(binh.name), findsOneWidget);
    expect(find.text(sep.name), findsOneWidget);
    expect(find.text(an.name), findsNothing);

    await tester.tap(find.text(binh.name));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(service.openedVia, {'binh': 'project_10'});
  });

  testWidgets('nhân viên nhắn quản lý thì không cần chat dự án chung',
      (tester) async {
    await show(tester, const NewChatScreen(), rooms: [projectRoom()]);
    await tester.tap(find.text(sep.name));
    await tester.pump();
    expect(service.openedVia, {'sep': null});
  });

  testWidgets('nhân viên chưa ở chat dự án nào thì được chỉ cách',
      (tester) async {
    await show(tester, const NewChatScreen());
    expect(find.textContaining('Nhờ quản lý thêm bạn'), findsOneWidget);
  });

  testWidgets('quản lý thêm bớt được thành viên', (tester) async {
    final room = projectRoom(members: [an]);
    await show(tester, ChatMembersScreen(room: room), me: sep, rooms: [room]);
    expect(find.text(sep.name), findsNothing);
    await tester.tap(find.text(binh.name));
    await tester.pump();
    await tester.tap(find.text(an.name));
    await tester.pump();
    expect(service.memberChanges, ['+binh', '-an']);
  });

  testWidgets('nhân viên chỉ xem được thành viên', (tester) async {
    final room = projectRoom(members: [an]);
    await show(tester, ChatMembersScreen(room: room), rooms: [room]);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text(sep.name), findsOneWidget);
  });

  testWidgets('nút chat hiện số chat chưa đọc', (tester) async {
    await show(tester, const Scaffold(body: ChatButton()));
    service.me.add(an);
    await tester.pump();
    service.rooms(an).add([projectRoom(last: longTalk.first)]);
    await tester.pump();
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('chế độ REST thì ẩn nút chat', (tester) async {
    chatService = null;
    await show(tester, const Scaffold(body: ChatButton()));
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsNothing);
  });
}
