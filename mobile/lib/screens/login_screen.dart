import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../i18n/language_provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/gradient_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    // Nếu vừa bị đá về đây do token hết hạn (401), báo cho người dùng biết lý do
    // thay vì im lặng hiện form đăng nhập.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (!auth.sessionExpired) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context
                .trOnce('Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.'),
          ),
          backgroundColor: AppTheme.rose500,
        ),
      );
      auth.acknowledgeSessionExpired();
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final success =
        await auth.login(_emailCtrl.text.trim(), _passwordCtrl.text);
    if (!mounted) return;
    // Thành công: KHÔNG gọi Navigator ở đây. `_RootGate` trong main.dart tự đổi
    // sang DashboardScreen khi isAuthenticated = true. Trước đây cả hai nơi
    // cùng điều hướng nên Dashboard bị mở 2 lần.
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error ?? context.trOnce('Đăng nhập thất bại')),
          backgroundColor: AppTheme.rose500,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<AuthProvider>().loading;
    return AuthLayout(
      icon: Icons.workspaces_outlined,
      title: context.tr('Chào mừng trở lại'),
      subtitle: context.tr('Đăng nhập vào TaskHub'),
      form: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: context.tr('Email'),
                prefixIcon: const Icon(Icons.email_outlined),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return context.trOnce('Vui lòng nhập email');
                }
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())) {
                  return context.trOnce('Email không hợp lệ');
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: context.tr('Mật khẩu'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppTheme.slate400,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return context.trOnce('Vui lòng nhập mật khẩu');
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            GradientButton(
              label: context.tr('Đăng nhập'),
              icon: Icons.login_rounded,
              loading: loading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
      // Wrap thay vì Row: ở màn hẹp / cỡ chữ lớn, câu hỏi và nút
      // sẽ xuống dòng thay vì tràn mép (RenderFlex overflow).
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            context.tr('Chưa có tài khoản?'),
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 13.5,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pushNamed(context, '/register'),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            child: Text(context.tr('Đăng ký ngay')),
          ),
        ],
      ),
    );
  }
}
