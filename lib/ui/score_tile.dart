import 'package:flutter/cupertino.dart';

import '../domain/models.dart';
import 'style.dart';
import 'widgets/pressable.dart';
import 'widgets/rolling_number.dart';

/// Một người chơi trên bảng điểm. Chạm để đổi 1 điểm, giữ để đếm nhanh; cả lần
/// giữ chỉ ghi một lần khi thả tay nên hoàn tác một lần là hết.
class ScoreTile extends StatefulWidget {
  const ScoreTile({
    super.key,
    required this.player,
    required this.color,
    required this.score,
    required this.gameNumber,
    required this.leading,
    required this.height,
    required this.onChange,
    this.tail = 0,
  });

  final Player player;
  final PlayerColor color;
  final int score;
  final int gameNumber;
  final bool leading;
  final double height;

  /// Phần màu kéo dài thêm bên dưới, nằm sau các nút kính ở đáy màn hình.
  final double tail;

  /// Null thì chỉ để xem, không có nút cộng trừ.
  final Future<void> Function(int delta)? onChange;

  @override
  State<ScoreTile> createState() => _ScoreTileState();
}

class _ScoreTileState extends State<ScoreTile>
    with SingleTickerProviderStateMixin {
  /// Chạy một lượt mỗi khi điểm đổi: nhãn "+5" bật ra và vệt sáng lan qua thẻ.
  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  int _delta = 0;

  /// Điểm đang đếm trong lúc giữ nút, chưa ghi.
  int _held = 0;

  @override
  void didUpdateWidget(ScoreTile old) {
    super.didUpdateWidget(old);
    if (old.gameNumber != widget.gameNumber) {
      _change.reset();
    } else if (old.score != widget.score) {
      _delta = widget.score - old.score;
      _change.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  Future<void> _commitHeld() async {
    if (_held == 0) return;
    // Giữ số đang hiện cho tới khi điểm mới về, để số không nhảy ngược.
    await widget.onChange!(_held);
    if (mounted) setState(() => _held = 0);
  }

  Widget _step(int step, {required bool wide}) {
    final button = Pressable(
      label: '${step > 0 ? 'Cộng' : 'Trừ'} 1 cho ${widget.player.name}',
      pressedScale: 0.8,
      onPressed: () => widget.onChange!(step),
      onHold: () => setState(() => _held += step),
      onHoldEnd: _commitHeld,
      child: SizedBox(
        width: 54,
        height: 48,
        child: Icon(
          step > 0 ? CupertinoIcons.add : CupertinoIcons.minus,
          size: 22,
          color: CupertinoColors.white,
        ),
      ),
    );
    return wide ? Expanded(child: button) : button;
  }

  Widget _stepper({required bool wide}) => DecoratedBox(
    decoration: const ShapeDecoration(
      shape: StadiumBorder(),
      color: Color(0x38000000),
    ),
    child: Row(
      mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
      children: [
        _step(-1, wide: wide),
        _step(1, wide: wide),
      ],
    ),
  );

  Widget _name(BuildContext context) => Row(
    children: [
      Expanded(
        child: Row(
          children: [
            Flexible(
              child: Text(
                widget.player.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.headline.copyWith(
                  fontSize: 20,
                  color: CupertinoColors.white,
                ),
              ),
            ),
            AnimatedScale(
              scale: widget.leading ? 1 : 0,
              duration: motion(context, widget.leading ? springy : quick),
              curve: widget.leading ? spring : Curves.easeIn,
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(
                  CupertinoIcons.star_fill,
                  size: 16,
                  color: const Color(0xFFFFE066),
                  semanticLabel: widget.leading ? 'Đang dẫn đầu' : null,
                ),
              ),
            ),
          ],
        ),
      ),
      ExcludeSemantics(
        child: _DeltaLabel(
          animation: _change,
          delta: _held == 0 ? _delta : _held,
          pinned: _held != 0,
          color: widget.color.deep,
        ),
      ),
    ],
  );

  Widget _score(BuildContext context, double size) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.bottomLeft,
    child: RollingNumber(
      widget.score + _held,
      style: context.title.copyWith(
        fontSize: size,
        height: 1,
        letterSpacing: -size * 0.04,
        color: CupertinoColors.white,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final readOnly = widget.onChange == null;
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 260;
        final digits = (widget.height * (narrow ? 0.4 : 0.56)).clamp(
          56.0,
          200.0,
        );
        return Container(
          height: widget.height + widget.tail,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            shape: rounded(34),
            gradient: widget.color.gradient,
          ),
          child: CustomPaint(
            painter: _SweepPainter(_change, widget.tail),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 16, 16 + widget.tail),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(28),
                    child: _name(context),
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _score(context, digits),
                          ),
                        ),
                        if (!narrow && !readOnly) ...[
                          const SizedBox(width: 12),
                          _stepper(wide: false),
                        ],
                      ],
                    ),
                  ),
                  if (narrow && !readOnly) ...[
                    const SizedBox(height: 8),
                    _stepper(wide: true),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Vệt sáng tròn lan từ góc nút cộng trừ ra cả thẻ rồi tan.
class _SweepPainter extends CustomPainter {
  _SweepPainter(this.animation, this.tail) : super(repaint: animation);

  final Animation<double> animation;
  final double tail;

  @override
  void paint(Canvas canvas, Size size) {
    if (!animation.isAnimating) return;
    final t = Curves.easeOutCubic.transform(animation.value);
    final center = Offset(size.width - 60, size.height - tail - 40);
    final radius = size.width * (0.2 + 1.1 * t);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0x00FFFFFF),
            CupertinoColors.white.withValues(alpha: 0.38 * (1 - t)),
            const Color(0x00FFFFFF),
          ],
          stops: const [0.35, 0.8, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.tail != tail;
}

class _DeltaLabel extends StatelessWidget {
  const _DeltaLabel({
    required this.animation,
    required this.delta,
    required this.pinned,
    required this.color,
  });

  final Animation<double> animation;
  final int delta;

  /// Đứng yên trong lúc còn giữ nút.
  final bool pinned;
  final Color color;

  static final _pop = CurveTween(curve: const Interval(0, 0.35, curve: spring));
  static final _leave = CurveTween(
    curve: const Interval(0.7, 1, curve: Curves.easeIn),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      if (!pinned && !animation.isAnimating) return const SizedBox.shrink();
      final still = pinned || MediaQuery.disableAnimationsOf(context);
      return Opacity(
        opacity: pinned ? 1 : 1 - _leave.evaluate(animation),
        child: Transform.scale(
          scale: still ? 1 : _pop.evaluate(animation),
          child: child,
        ),
      );
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
      decoration: const ShapeDecoration(
        shape: StadiumBorder(),
        color: CupertinoColors.white,
      ),
      child: Text(
        formatDelta(delta),
        textScaler: TextScaler.noScaling,
        style: context.body.copyWith(fontWeight: FontWeight.w800, color: color),
      ),
    ),
  );
}
