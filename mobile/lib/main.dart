import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'i18n/language_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/data_provider.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/data_source.dart';
import 'theme/app_theme.dart';

/// Dùng để điều hướng từ ngoài cây widget — cụ thể là khi token hết hạn (401)
/// trong lúc người dùng đang ở một màn được push chồng lên (vd AI Gợi ý).
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  // AuthProvider() đọc SharedPreferences ngay trong constructor, nên binding
  // phải được khởi tạo TRƯỚC: nếu không, khôi phục phiên đăng nhập ném lỗi
  // "ServicesBinding.instance ... not been initialized" và người dùng đã
  // đăng nhập vẫn bị đưa về màn hình đăng nhập mỗi lần mở app.
  WidgetsFlutterBinding.ensureInitialized();

  // Chọn nguồn dữ liệu TRƯỚC khi tạo provider: AuthProvider đọc lại phiên đăng
  // nhập từ nguồn đó ngay trong constructor.
  try {
    await initDataSource();
  } catch (e) {
    runApp(_StartupError('$e'));
    return;
  }

  final auth = AuthProvider();
  final data = DataProvider();

  // Khi phiên kết thúc (đăng xuất hoặc token hết hạn): xoá cache dữ liệu của
  // tài khoản cũ và đóng mọi màn đã push để lộ ra _RootGate → màn đăng nhập.
  auth.onSessionCleared = () {
    data.clearAll();
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
  };

  runApp(App(auth: auth, data: data));
}

class _StartupError extends StatelessWidget {
  final String message;

  const _StartupError(this.message);

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(message, textAlign: TextAlign.center),
              ),
            ),
          ),
        ),
      );
}

class App extends StatelessWidget {
  final AuthProvider auth;
  final DataProvider data;

  const App({super.key, required this.auth, required this.data});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: data),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: MaterialApp(
        title: 'TaskHub',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light,
        // `home` phản ứng trực tiếp theo trạng thái đăng nhập thay vì để màn
        // login và một route-guard cùng gọi Navigator — đó chính là nguyên nhân
        // Dashboard bị mở 2 lần sau khi đăng nhập.
        home: const _RootGate(),
        routes: {
          '/register': (_) => const RegisterScreen(),
        },
      ),
    );
  }
}

/// Nguồn sự thật DUY NHẤT cho việc chọn màn gốc.
///
/// Đăng nhập/đăng xuất chỉ đổi state, không gọi Navigator, nên không thể xảy ra
/// chuyện hai nơi cùng push `/dashboard`.
class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final isAuthenticated =
        context.select<AuthProvider, bool>((a) => a.isAuthenticated);
    return isAuthenticated ? const DashboardScreen() : const LoginScreen();
  }
}
