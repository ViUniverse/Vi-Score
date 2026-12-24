import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/score_store.dart';
import 'game_controller.dart';
import 'speech/device_audio.dart';
import 'speech/owner_voice.dart';
import 'speech/speech_model.dart';
import 'speech/voice_controller.dart';
import 'ui/scoreboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF00796B),
      brightness: brightness,
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vi-Score',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: ScoreboardScreen(controller: controller, voice: voice),
  );
}
