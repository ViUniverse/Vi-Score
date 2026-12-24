import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../style.dart';

/// Nền loang màu của người chơi. Mỗi lần [step] tăng, các mảng màu trôi sang
/// chỗ mới rồi dừng, nên lúc không ai ghi điểm thì không tốn pin.
class Ambient extends StatelessWidget {
  const Ambient({
    super.key,
    required this.colors,
    required this.child,
    this.step = 0,
  });

  final List<Color> colors;
  final int step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: const Color(0x00000000),
            systemNavigationBarColor: const Color(0x00000000),
          ),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: TweenAnimationBuilder(
                tween: Tween<double>(end: step.toDouble()),
                duration: motion(context, const Duration(milliseconds: 1600)),
                curve: Curves.easeInOutCubic,
                builder: (context, phase, _) => CustomPaint(
                  painter: _AmbientPainter(colors, phase, dark: dark),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter(this.colors, this.phase, {required this.dark});

  final List<Color> colors;
  final double phase;
  final bool dark;

  static const _anchors = [
    Offset(0.05, 0.05),
    Offset(1, 0.3),
    Offset(0.1, 0.75),
    Offset(0.95, 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()..color = dark ? const Color(0xFF050507) : const Color(0xFFF6F6FA),
    );
    final radius = size.longestSide * 0.52;
    for (final (i, anchor) in _anchors.indexed) {
      final angle = phase * 0.9 + i * 1.7;
      final center =
          Offset(anchor.dx * size.width, anchor.dy * size.height) +
          Offset(math.cos(angle), math.sin(angle)) * size.width * 0.16;
      final color = colors[i % colors.length];
      canvas.drawRect(
        area,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: dark ? 0.42 : 0.34),
              color.withValues(alpha: dark ? 0.14 : 0.12),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.phase != phase || old.dark != dark || old.colors != colors;
}
