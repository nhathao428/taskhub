import '../models/chat.dart';
import '../models/project.dart';

const kChatPageSize = 30;
const kChatMaxLength = 2000;

/// Chat nội bộ. Mọi lỗi đều là `ApiException` như ở `DataSource`.
abstract class ChatService {
  /// Tài khoản đang đăng nhập, phát lại khi vai trò bị đổi.
  Stream<ChatPerson> watchMe();

  Stream<List<ChatRoom>> watchRooms(ChatPerson me);

  /// Lần cuối mình đọc từng chat, theo ID chat.
  Stream<Map<String, DateTime>> watchReadMarks();
  Future<void> markRead(String roomId);

  /// [kChatPageSize] tin mới nhất, từ cũ đến mới.
  Stream<List<ChatMessage>> watchLatestMessages(String roomId);
  Future<List<ChatMessage>> loadOlderMessages(String roomId, String beforeId);

  /// Xong khi server đã nhận. Mất mạng thì chờ tới khi có mạng lại.
  Future<void> send(String roomId, String text);

  /// Mọi tài khoản trong hệ thống. Chỉ quản lý gọi được.
  Future<List<ChatPerson>> loadPeople();

  /// Nhân viên phải truyền [viaRoomId], chat dự án mà cả hai cùng tham gia, trừ
  /// khi người kia là quản lý.
  Future<ChatRoom> openDirect(ChatPerson other, {String? viaRoomId});

  /// Mở chat nhóm của dự án, tạo mới nếu chưa có. Chỉ quản lý gọi được.
  Future<ChatRoom> openProject(Project project);
  Future<void> setMember(String roomId, ChatPerson person, bool isMember);

  /// Quản lý vào chat dự án thì để lại tên, để nhân viên biết mà nhắn riêng.
  Future<void> showMyName(String roomId);
}

/// null ở chế độ REST: backend chưa có chat nên app ẩn hẳn mục này.
ChatService? chatService;
