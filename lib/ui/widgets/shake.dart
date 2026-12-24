import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../style.dart';

/// Lắc ngang mỗi khi [trigger] đổi sang một giá trị khác null, như ô mật khẩu
/// sai trên iPhone.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});

  final Object? trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this);

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger == null || widget.trigger == old.trigger) return;
    _shake
      ..duration = motion(context, const Duration(milliseconds: 420))
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _shake,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        math.sin(_shake.value * math.pi * 6) * 9 * (1 - _shake.value),
        0,
      ),
      child: child,
    ),
    child: widget.child,
  );
}
