import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../style.dart';

/// Vùng bấm co lại dưới ngón tay rồi nảy về, kèm một nhịp rung nhẹ.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.onHold,
    this.onHoldEnd,
    this.pressedScale = 0.9,
    this.toggled,
    this.dimWhenDisabled = true,
    this.haptic = HapticFeedback.selectionClick,
  });

  /// Lời đọc cho trình đọc màn hình, thay cho nội dung của [child].
  final String label;

  /// Null thì không bấm được, và mờ đi nếu [dimWhenDisabled].
  final VoidCallback? onPressed;

  /// Gọi lặp lại, nhanh dần, trong lúc giữ.
  final VoidCallback? onHold;

  /// Gọi khi thả tay hoặc khi thao tác giữ bị ngắt.
  final VoidCallback? onHoldEnd;
  final double pressedScale;

  /// Trạng thái bật/tắt nếu đây là một công tắc.
  final bool? toggled;
  final bool dimWhenDisabled;
  final Future<void> Function() haptic;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  static const _firstRepeat = Duration(milliseconds: 180);
  static const _fastestRepeat = Duration(milliseconds: 50);

  bool _down = false;
  Timer? _repeat;

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  void _setDown(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  void _press() {
    unawaited(widget.haptic());
    widget.onPressed?.call();
  }

  void _hold([Duration wait = _firstRepeat]) {
    unawaited(widget.haptic());
    widget.onHold?.call();
    final next = wait * 0.9;
    _repeat = Timer(
      wait,
      () => _hold(next < _fastestRepeat ? _fastestRepeat : next),
    );
  }

  void _endHold() {
    _setDown(false);
    if (_repeat == null) return;
    _repeat?.cancel();
    _repeat = null;
    widget.onHoldEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final holds = enabled && widget.onHold != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      toggled: widget.toggled,
      label: widget.label,
      onTap: enabled ? _press : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setDown(true) : null,
        onTapUp: enabled ? (_) => _setDown(false) : null,
        onTapCancel: enabled ? () => _setDown(false) : null,
        onTap: enabled ? _press : null,
        onLongPressStart: holds
            ? (_) {
                _setDown(true);
                _hold();
              }
            : null,
        onLongPressEnd: holds ? (_) => _endHold() : null,
        onLongPressCancel: holds ? _endHold : null,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : 1,
          duration: motion(
            context,
            _down ? const Duration(milliseconds: 90) : springy,
          ),
          curve: _down ? Curves.easeOut : spring,
          child: AnimatedOpacity(
            opacity: enabled || !widget.dimWhenDisabled ? 1 : 0.35,
            duration: motion(context, quick),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Nút biểu tượng. Vùng bấm luôn đủ 44 điểm.
class CircleButton extends StatelessWidget {
  const CircleButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 48,
    this.iconSize = 21,
    this.background = const Color(0x00000000),
    this.foreground = CupertinoColors.label,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Pressable(
    label: label,
    onPressed: onPressed,
    pressedScale: 0.82,
    child: SizedBox.square(
      dimension: size < 44 ? 44 : size,
      child: Center(
        child: AnimatedContainer(
          duration: motion(context, quick),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.resolve(background),
          ),
          child: AnimatedSwitcher(
            duration: motion(context, quick),
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Icon(
              icon,
              key: ValueKey(icon),
              size: iconSize,
              color: context.resolve(foreground),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Nút chữ dạng viên thuốc.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.icon,
    this.filled = true,
  });

  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = filled
        ? CupertinoColors.white
        : context.resolve(CupertinoColors.label);
    return Pressable(
      label: text,
      onPressed: onPressed,
      pressedScale: 0.96,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: filled
              ? accentGlass
              : context.resolve(CupertinoColors.tertiarySystemFill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            if (icon != null) Icon(icon, size: 20, color: color),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: context.headline.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
