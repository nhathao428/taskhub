import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'aurora_background.dart';
import 'responsive.dart';

/// Khung chung cho Đăng nhập / Đăng ký.
/// Màn dọc: logo, biểu mẫu, liên kết xếp từ trên xuống.
/// Màn ngang: logo và liên kết bên trái, biểu mẫu bên phải.
class AuthLayout extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget form;
  final Widget footer;

  const AuthLayout({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.form,
    required this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final landscape = isLandscapePhone(context);
    final header = _header();
    final card = _card();

    return Scaffold(
      backgroundColor: AppTheme.slate950,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: landscape ? 800 : 420),
                child: landscape
                    ? Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                header,
                                const SizedBox(height: 12),
                                footer,
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(child: card),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          const SizedBox(height: 26),
                          card,
                          const SizedBox(height: 18),
                          footer,
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppTheme.brand600,
            borderRadius: BorderRadius.circular(18),
            boxShadow: AppTheme.brandGlow,
          ),
          child: Icon(icon, color: Colors.white, size: 32),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13.5),
        ),
      ],
    );
  }

  Widget _card() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: form,
    );
  }
}
