import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ChatAvatar extends StatelessWidget {
  /// null = biểu tượng dự án.
  final String? name;
  final double size;
  const ChatAvatar({super.key, this.name, this.size = 44});
  const ChatAvatar.project({super.key, this.size = 44}) : name = null;

  static const _colors = [
    (AppTheme.brand600, AppTheme.brand100),
    (Color(0xFF0369A1), AppTheme.sky100),
    (Color(0xFF047857), AppTheme.emerald100),
    (Color(0xFFB45309), AppTheme.amber100),
  ];

  /// Tên tiếng Việt: chữ cái đầu của họ và của tên gọi ở cuối.
  static String initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    final first = words.first.characters.take(1).toString();
    final last =
        words.length > 1 ? words.last.characters.take(1).toString() : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    final (fg, bg) = name == null
        ? (AppTheme.sky500, AppTheme.sky100)
        : _colors[name.codeUnits.fold(0, (a, b) => a + b) % _colors.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: name == null
            ? Icon(Icons.folder_rounded, color: fg, size: size * 0.5)
            : Text(
                initials(name),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: fg,
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}
