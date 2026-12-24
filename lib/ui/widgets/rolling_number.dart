import 'package:flutter/cupertino.dart';

import '../style.dart';

/// Số có từng chữ số cuộn lên khi tăng và cuộn xuống khi giảm.
class RollingNumber extends StatefulWidget {
  const RollingNumber(this.value, {super.key, required this.style});

  final int value;
  final TextStyle style;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  bool _up = true;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _up = widget.value > old.value;
  }

  @override
  Widget build(BuildContext context) {
    final text = '${widget.value}';
    final style = widget.style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: AnimatedSize(
        duration: motion(context, quick),
        curve: Curves.easeOutCubic,
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < text.length; i++)
              // Tính vị trí từ bên phải để hàng đơn vị luôn là hàng đơn vị.
              _Digit(
                text[i],
                key: ValueKey(text.length - i),
                up: _up,
                style: style,
              ),
          ],
        ),
      ),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit(this.char, {super.key, required this.up, required this.style});

  final String char;
  final bool up;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: motion(context, const Duration(milliseconds: 380)),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final entering = child.key == ValueKey(char);
        return SlideTransition(
          position: Tween(
            begin: Offset(0, entering == up ? 0.8 : -0.8),
            end: Offset.zero,
          ).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: Text(char, key: ValueKey(char), style: style),
    ),
  );
}
