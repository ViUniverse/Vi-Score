import 'dart:async';

import 'package:flutter/cupertino.dart';

import '../domain/models.dart';
import '../game_controller.dart';
import '../speech/voice_controller.dart';
import 'enrollment_screen.dart';
import 'players_sheet.dart';
import 'score_tile.dart';
import 'style.dart';
import 'widgets/ambient.dart';
import 'widgets/glass.dart';
import 'widgets/pressable.dart';

enum _Step { welcome, players, microphone, voice }

/// Phần chào lần đầu mở app. Chỉ bước thêm người chơi là bắt buộc.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
    required this.voice,
    required this.onDone,
  });

  final GameController controller;
  final VoiceController voice;
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  _Step _step = _Step.welcome;
  bool _forward = true;

  void _go(_Step step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
    });
  }

  void _back() => _go(_Step.values[_step.index - 1]);

  Future<void> _allowMicrophone() async {
    final allowed = await widget.voice.requestMicrophone();
    if (!mounted) return;
    // Không có micro thì chưa học giọng được; bảng điểm vẫn bấm và gõ được.
    allowed ? _go(_Step.voice) : widget.onDone();
  }

  Future<void> _learnVoice() async {
    await openEnrollment(context, widget.voice);
    if (mounted && widget.voice.settings.owner != null) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == _Step.welcome,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: CupertinoPageScaffold(
      child: Ambient(
        step: _step.index,
        colors: [for (var i = 0; i < 4; i++) playerColor(i).bright],
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              children: [
                _header(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: motion(
                      context,
                      const Duration(milliseconds: 460),
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    // Hàm mới mỗi lần dựng để trang cũ cũng đổi hướng theo.
                    transitionBuilder: (child, animation) =>
                        _slide(child, animation),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _page(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _slide(Widget child, Animation<double> animation) {
    final entering = child.key == ValueKey(_step);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: Offset(entering == _forward ? 0.3 : -0.3, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  Widget _header() => SizedBox(
    height: 48,
    child: Row(
      children: [
        SizedBox(
          width: 48,
          child: _step == _Step.welcome
              ? null
              : Glass(
                  child: CircleButton(
                    label: 'Quay lại',
                    icon: CupertinoIcons.chevron_back,
                    onPressed: _back,
                  ),
                ),
        ),
        Expanded(
          child: Semantics(
            label: 'Bước ${_step.index + 1} trên ${_Step.values.length}',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                for (final step in _Step.values)
                  AnimatedContainer(
                    duration: motion(context, springy),
                    curve: Curves.easeOutCubic,
                    width: step == _step ? 26 : 8,
                    height: 8,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: context
                          .resolve(CupertinoColors.label)
                          .withValues(alpha: step == _step ? 0.85 : 0.2),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );

  Widget _page(BuildContext context) => switch (_step) {
    _Step.welcome => _Page(
      art: const _SpokenScoreDemo(),
      title: 'Nói là có điểm',
      body: 'Gọi tên và số điểm, app ghi giúp bạn. Không cần mạng.',
      primary: PillButton(text: 'Bắt đầu', onPressed: () => _go(_Step.players)),
    ),
    _Step.players => ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text('Ai đang chơi?', style: context.title),
          const SizedBox(height: 6),
          Text(
            'App sẽ nghe theo đúng tên bạn đặt ở đây.',
            style: context.body.copyWith(
              color: context.resolve(CupertinoColors.secondaryLabel),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(child: PlayerEditor(controller: widget.controller)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: PillButton(
              text: 'Tiếp tục',
              onPressed: widget.controller.state.players.isEmpty
                  ? null
                  : () => _go(_Step.microphone),
            ),
          ),
        ],
      ),
    ),
    _Step.microphone => _Page(
      art: const _Symbol(CupertinoIcons.mic_fill, accentGradient),
      title: 'Cho app nghe bạn',
      body:
          'Giọng nói được xử lý ngay trên máy, không gửi đi đâu. Không cho '
          'phép thì bạn vẫn bấm hoặc gõ để ghi điểm.',
      primary: PillButton(text: 'Tiếp tục', onPressed: _allowMicrophone),
    ),
    _Step.voice => _Page(
      art: _Symbol(CupertinoIcons.waveform, playerColor(2).gradient),
      title: 'Chỉ nghe giọng bạn?',
      body:
          'Đọc ${enrollmentPrompts.length} câu mẫu để app bỏ qua giọng của '
          'người khác. Bạn đổi lại được bất cứ lúc nào.',
      primary: PillButton(text: 'Đọc câu mẫu', onPressed: _learnVoice),
      secondary: PillButton(
        text: 'Để sau',
        filled: false,
        onPressed: widget.onDone,
      ),
    ),
  };
}

class _Page extends StatelessWidget {
  const _Page({
    required this.art,
    required this.title,
    required this.body,
    required this.primary,
    this.secondary,
  });

  final Widget art;
  final String title;
  final String body;
  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            clipBehavior: Clip.none,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  art,
                  const SizedBox(height: 36),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: context.title.copyWith(fontSize: 38),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: context.body.copyWith(
                      fontSize: 18,
                      height: 1.35,
                      color: context.resolve(CupertinoColors.secondaryLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      primary,
      ?secondary,
    ],
  );
}

/// Biểu tượng lớn nảy ra khi trang hiện lên.
class _Symbol extends StatelessWidget {
  const _Symbol(this.icon, this.gradient);

  final IconData icon;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(begin: 0.4, end: 1),
    duration: motion(context, const Duration(milliseconds: 800)),
    curve: spring,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: Container(
      width: 136,
      height: 136,
      decoration: ShapeDecoration(shape: rounded(44), gradient: gradient),
      child: Icon(icon, size: 68, color: CupertinoColors.white),
    ),
  );
}

/// Minh hoạ: câu nói hiện từng từ rồi điểm tự đổi.
class _SpokenScoreDemo extends StatefulWidget {
  const _SpokenScoreDemo();

  @override
  State<_SpokenScoreDemo> createState() => _SpokenScoreDemoState();
}

class _SpokenScoreDemoState extends State<_SpokenScoreDemo> {
  static const _lines = [
    (['Linh', 'cộng', 'năm'], 5),
    (['Linh', 'trừ', 'hai'], -2),
    (['Linh', 'cộng', 'mười'], 10),
  ];
  static const _word = Duration(milliseconds: 380);

  /// Số nhịp cho mỗi câu: ba từ, một nhịp ghi điểm, rồi nghỉ.
  static const _beats = 8;

  Timer? _timer;
  int _beat = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beat = 3;
      return;
    }
    // Chạy hết các câu một lượt rồi dừng.
    _timer = Timer.periodic(_word, (timer) {
      if (_beat >= _lines.length * _beats - 1) return timer.cancel();
      setState(() => _beat++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = _beat ~/ _beats, beat = _beat % _beats;
    final (words, _) = _lines[line];
    var score = 0;
    for (var i = 0; i <= line; i++) {
      if (i < line || beat >= 3) score += _lines[i].$2;
    }
    return ExcludeSemantics(
      child: Column(
        children: [
          ScoreTile(
            player: const Player(id: 'demo', name: 'Linh'),
            color: playerColor(0),
            score: score,
            gameNumber: 1,
            leading: score > 0,
            height: 190,
            onChange: null,
          ),
          Transform.translate(
            offset: const Offset(0, -26),
            child: Glass(
              radius: 28,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 15,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(CupertinoIcons.mic_fill, size: 22),
                    for (final (i, word) in words.indexed)
                      AnimatedOpacity(
                        duration: i <= beat ? quick : Duration.zero,
                        opacity: i <= beat ? 1 : 0.18,
                        child: Text(
                          word,
                          style: context.headline.copyWith(fontSize: 20),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
