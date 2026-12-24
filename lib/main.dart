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

class _HomeState extends State<_Home> {
  late bool _welcoming = widget.controller.state.isFresh;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motion(context, const Duration(milliseconds: 500)),
    child: _welcoming
        ? OnboardingScreen(
            controller: widget.controller,
            voice: widget.voice,
            onDone: () => setState(() => _welcoming = false),
          )
        : ScoreboardScreen(controller: widget.controller, voice: widget.voice),
  );
}
