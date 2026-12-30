class ChatPerson {
  final String uid;
  final String name;
  final bool isManager;

  const ChatPerson({
    required this.uid,
    required this.name,
    this.isManager = false,
  });
}

class ChatMessage {
  final String id;
  final String text;
  final String senderUid;
  final String senderName;
  final DateTime sentAt;

  /// Đã hiện trên máy mình nhưng server chưa xác nhận.
  final bool pending;

  const ChatMessage({
    required this.id,
    required this.text,
    required this.senderUid,
    required this.senderName,
    required this.sentAt,
    this.pending = false,
  });
}

class ChatRoom {
  final String id;
  final bool isDirect;
  final int? projectId;
  final String? projectName;

  /// Những người được vào nhờ có tên trong danh sách. Quản lý vào được mọi chat
  /// dự án mà không cần nằm ở đây.
  final List<String> memberUids;

  /// Tên hiển thị theo uid: thành viên, cộng các quản lý đã từng mở chat.
  final Map<String, String> people;
  final ChatMessage? lastMessage;

  const ChatRoom({
    required this.id,
    required this.isDirect,
    this.projectId,
    this.projectName,
    this.memberUids = const [],
    this.people = const {},
    this.lastMessage,
  });

  static String projectRoomId(int projectId) => 'project_$projectId';

  /// Hai người chỉ có đúng một chat riêng, dù ai mở trước.
  static String directRoomId(String a, String b) =>
      a.compareTo(b) < 0 ? 'dm_${a}_$b' : 'dm_${b}_$a';

  String titleFor(String myUid) {
    if (!isDirect) return projectName ?? '';
    final other = memberUids.where((uid) => uid != myUid).firstOrNull;
    return people[other] ?? '';
  }
}
