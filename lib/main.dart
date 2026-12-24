import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'data/score_store.dart';
import 'game_controller.dart';
import 'speech/device_audio.dart';
import 'speech/owner_voice.dart';
import 'speech/speech_model.dart';
import 'speech/voice_controller.dart';
import 'ui/onboarding_screen.dart';
import 'ui/scoreboard_screen.dart';
import 'ui/style.dart';
import 'ui/widgets/glass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  await loadGlass();
  final controller = GameController(await ScoreStore.open());
  await controller.load();
  final voice = VoiceController(
    game: controller,
    microphone: DeviceMicrophone(),
    loadTranscriber: loadBundledRecognizer,
    loadTools: loadBundledVoiceTools,
    speaker: DeviceSpeaker(),
    background: DeviceBackgroundListening(),
    settingsStore: FileVoiceSettingsStore(voiceSettingsFile),
    onCalled: HapticFeedback.heavyImpact,
  );
  runApp(ViScoreApp(controller: controller, voice: voice));
  unawaited(voice.warmUp());
}

class ViScoreApp extends StatelessWidget {
  const ViScoreApp({super.key, required this.controller, required this.voice});

  final GameController controller;
  final VoiceController voice;

  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: 'Vi-Score',
    debugShowCheckedModeBanner: false,
    theme: const CupertinoThemeData(
      primaryColor: accent,
      primaryContrastingColor: CupertinoColors.white,
      scaffoldBackgroundColor: CupertinoColors.systemGroupedBackground,
    ),
    home: _Home(controller: controller, voice: voice),
  );
}

/// Vừa cài thì đi qua phần chào trước, xong thì chuyển dần sang bảng điểm.
class _Home extends StatefulWidget {
  const _Home({required this.controller, required this.voice});

  final GameController controller;
  final VoiceController voice;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> with SingleTickerProviderStateMixin {
  late final _change = AnimationController(vsync: this);
  late bool _welcoming = widget.controller.state.isFresh;

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  // Phủ màu nền rồi mở ra. Làm mờ cả trang có kính thì Android chớp màn đen.
  Future<void> _finishWelcome() async {
    if (_change.isAnimating) return;
    final duration = motion(context, const Duration(milliseconds: 220));
    await _change.animateTo(1, duration: duration, curve: Curves.easeIn);
    if (!mounted) return;
    setState(() => _welcoming = false);
    await _change.animateTo(0, duration: duration * 1.5, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final background = context.resolve(
      CupertinoTheme.of(context).scaffoldBackgroundColor,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: _welcoming
              ? OnboardingScreen(
                  controller: widget.controller,
                  voice: widget.voice,
                  onDone: _finishWelcome,
                )
              : ScoreboardScreen(
                  controller: widget.controller,
                  voice: widget.voice,
                ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _change,
              builder: (context, _) => _change.value == 0
                  ? const SizedBox.shrink()
                  : ColoredBox(
                      color: background.withValues(alpha: _change.value),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
