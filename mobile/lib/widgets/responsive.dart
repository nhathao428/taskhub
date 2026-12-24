import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Lề ngang chung của mọi màn, trùng với lề tiêu đề AppBar (16) để tiêu đề,
/// thẻ và nút cùng nằm trên một đường thẳng.
const double kPagePadding = 16;

/// Khoảng trống cuối danh sách để nút nổi (FAB) không che thẻ cuối.
const double kFabClearance = 96;

/// Từ bề rộng này trở lên thẻ được xếp hai cột.
const double kTwoColumnWidth = 600;

/// Điện thoại xoay ngang: rộng nhưng rất thấp.
bool isLandscapePhone(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < 500;
}

/// Giữ nội dung nằm trong vùng an toàn hai bên (tai thỏ khi xoay ngang).
class PageBody extends StatelessWidget {
  final Widget child;
  const PageBody({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, bottom: false, child: child);
}

/// Xếp thẻ một cột khi màn dọc, hai cột cao bằng nhau khi đủ rộng.
class CardRows extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const CardRows({super.key, required this.children, this.gap = 10});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= kTwoColumnWidth ? 2 : 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                child: columns == 1
                    ? children[i]
                    : IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: children[i]),
                            SizedBox(width: gap),
                            Expanded(
                              child: i + 1 < children.length
                                  ? children[i + 1]
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class CardList extends StatelessWidget {
  final List<Widget> children;
  const CardList({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return PageBody(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            kPagePadding, 4, kPagePadding, kFabClearance),
        children: [CardRows(children: children)],
      ),
    );
  }
}

/// Bảng trượt từ dưới lên. Nội dung cuộn được nên không tràn khi xoay ngang.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.slate200,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

class DialogButtons extends StatelessWidget {
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  const DialogButtons({
    super.key,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 46);
    return Row(
      children: [
        Expanded(
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: size),
            onPressed: onCancel,
            child: Text(cancelLabel),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: size),
            onPressed: onConfirm,
            child: Text(confirmLabel),
          ),
        ),
      ],
    );
  }
}
