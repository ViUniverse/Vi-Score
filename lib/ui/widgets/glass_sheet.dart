import 'package:flutter/cupertino.dart';

import '../style.dart';
import 'glass.dart';
import 'pressable.dart';

/// Tấm kính trượt lên từ đáy, cách mép màn hình một khoảng. Kéo xuống, chạm ra
/// ngoài hoặc bấm nút đều đóng được.
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required String title,
  required Widget child,
}) => showCupertinoModalPopup<T>(
  context: context,
  barrierColor: const Color(0x33000000),
  builder: (_) => _GlassSheet(title: title, child: child),
);

class _GlassSheet extends StatefulWidget {
  const _GlassSheet({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<_GlassSheet> createState() => _GlassSheetState();
}

class _GlassSheetState extends State<_GlassSheet>
    with SingleTickerProviderStateMixin {
  static const _closeDistance = 90.0, _closeSpeed = 700.0;

  late final _drag = AnimationController.unbounded(vsync: this);

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  void _onDrag(DragUpdateDetails details) {
    final next = _drag.value + details.delta.dy;
    // Kéo lên thì ghì lại như dây thun.
    _drag.value = next < 0 ? next * 0.4 : next;
  }

  void _onDragEnd(DragEndDetails details) {
    if (_drag.value > _closeDistance ||
        details.velocity.pixelsPerSecond.dy > _closeSpeed) {
      Navigator.of(context).pop();
      return;
    }
    _drag.animateTo(0, duration: motion(context, springy), curve: spring);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final below = media.viewInsets.bottom > 0
        ? media.viewInsets.bottom
        : media.padding.bottom;
    return AnimatedPadding(
      duration: motion(context, quick),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.fromLTRB(8, media.padding.top + 24, 8, below + 8),
      child: AnimatedBuilder(
        animation: _drag,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, _drag.value), child: child),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Glass.thick(
            child: DefaultTextStyle(
              style: context.body,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: _onDrag,
                    onVerticalDragEnd: _onDragEnd,
                    child: _header(context),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: widget.child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Column(
    children: [
      const SizedBox(height: 8),
      Container(
        width: 38,
        height: 5,
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: context.resolve(CupertinoColors.tertiaryLabel),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 6, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  widget.title,
                  style: context.title.copyWith(fontSize: 26),
                ),
              ),
            ),
            CircleButton(
              label: 'Xong',
              icon: CupertinoIcons.checkmark_alt,
              size: 44,
              background: accent,
              foreground: CupertinoColors.systemBackground,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ],
  );
}
