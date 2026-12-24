import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../speech/voice_controller.dart';
import '../style.dart';
import 'glass.dart';
import 'pressable.dart';

/// Nút nói. Khi nghe thì đổi màu và hiện sóng âm thật từ micro; phần sáng rút
/// dần cho biết còn nghe bao lâu.
class VoiceCapsule extends StatefulWidget {
  const VoiceCapsule({
    super.key,
    required this.voice,
    required this.text,
    required this.label,
    required this.onPressed,
  });

  static const height = 64.0;

  final VoiceController voice;

  /// Chữ trên nút lúc đang chờ bấm.
  final String text;

  /// Lời đọc cho trình đọc màn hình.
  final String label;
  final VoidCallback? onPressed;

  @override
  State<VoiceCapsule> createState() => _VoiceCapsuleState();
}

class _VoiceCapsuleState extends State<VoiceCapsule>
    with SingleTickerProviderStateMixin {
  late final _countdown = AnimationController(
    vsync: this,
    duration: widget.voice.window,
  );
  late VoiceStatus _status = widget.voice.status;

  @override
  void initState() {
    super.initState();
    if (_status == VoiceStatus.listening) _countdown.forward();
    widget.voice.addListener(_onVoice);
  }

  @override
  void didUpdateWidget(VoiceCapsule old) {
    super.didUpdateWidget(old);
    if (old.voice == widget.voice) return;
    old.voice.removeListener(_onVoice);
    widget.voice.addListener(_onVoice);
  }

  @override
  void dispose() {
    widget.voice.removeListener(_onVoice);
    _countdown.dispose();
    super.dispose();
  }

  void _onVoice() {
    final status = widget.voice.status;
    if (status == _status) return;
    setState(() => _status = status);
    if (status == VoiceStatus.listening) {
      _countdown.forward(from: 0);
    } else {
      _countdown.reset();
    }
  }

  Widget _content(BuildContext context) {
    const white = CupertinoColors.white;
    return switch (_status) {
      VoiceStatus.recognizing => const CupertinoActivityIndicator(
        key: ValueKey('busy'),
        color: white,
        radius: 13,
      ),
      VoiceStatus.listening => Padding(
        key: const ValueKey('listening'),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(
          spacing: 14,
          children: [
            Expanded(child: _Waveform(level: widget.voice.level)),
            if (!widget.voice.handsFree)
              const Icon(CupertinoIcons.stop_fill, color: white, size: 22),
          ],
        ),
      ),
      VoiceStatus.idle => Row(
        key: const ValueKey('idle'),
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          ValueListenableBuilder(
            valueListenable: widget.voice.level,
            builder: (context, level, child) => AnimatedScale(
              // Đang nghe suốt ván thì micro nhún theo tiếng nói.
              scale: 1 + 0.35 * level,
              duration: motion(context, const Duration(milliseconds: 140)),
              child: child,
            ),
            child: const Icon(CupertinoIcons.mic_fill, color: white, size: 24),
          ),
          Flexible(
            child: Text(
              widget.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.headline.copyWith(color: white),
            ),
          ),
        ],
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    const radius = VoiceCapsule.height / 2;
    final listening = _status == VoiceStatus.listening;
    return Pressable(
      label: widget.label,
      onPressed: widget.onPressed,
      // Kính của Apple phồng lên khi chạm.
      pressedScale: 1.04,
      // Đang xử lý thì đã có vòng xoay, không cần mờ thêm.
      dimWhenDisabled: false,
      haptic: HapticFeedback.mediumImpact,
      child: SizedBox(
        height: VoiceCapsule.height,
        child: Glass(
          radius: radius,
          color: listening ? listeningGlass : accentGlass,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: CustomPaint(
              painter: _CountdownPainter(_countdown),
              child: Center(
                child: AnimatedSwitcher(
                  duration: motion(context, quick),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.8, end: 1.0).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _content(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountdownPainter extends CustomPainter {
  _CountdownPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value == 0) return;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * (1 - progress.value), size.height),
      Paint()..color = const Color(0x2EFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_CountdownPainter old) => false;
}

/// Các vạch chạy từ phải sang trái, vạch cao là lúc nói to.
class _Waveform extends StatefulWidget {
  const _Waveform({required this.level});

  final ValueListenable<double> level;

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform> {
  static const _interval = Duration(milliseconds: 60);

  final _levels = ValueNotifier(List.filled(48, 0.0));
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_interval, (_) {
      _levels.value = [..._levels.value.skip(1), widget.level.value];
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _levels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.fromHeight(34),
    painter: _WaveformPainter(_levels),
  );
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.levels) : super(repaint: levels);

  final ValueListenable<List<double>> levels;

  static const _step = 7.0, _width = 3.5;

  @override
  void paint(Canvas canvas, Size size) {
    final values = levels.value;
    final count = (size.width / _step).floor().clamp(0, values.length);
    final paint = Paint()
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final x = size.width - _width / 2 - i * _step;
      final half =
          values[values.length - 1 - i] * (size.height - _width) / 2 + 0.01;
      // Vạch cũ mờ dần về bên trái.
      paint.color = CupertinoColors.white.withValues(
        alpha: 1 - 0.7 * i / count,
      );
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) => old.levels != levels;
}
