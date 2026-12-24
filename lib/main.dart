import 'package:flutter/material.dart';

import 'data/score_store.dart';
import 'game_controller.dart';
import 'ui/scoreboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = GameController(await ScoreStore.open());
  await controller.load();
  runApp(ViScoreApp(controller: controller));
}

class ViScoreApp extends StatelessWidget {
  const ViScoreApp({super.key, required this.controller});

  final GameController controller;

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
    home: ScoreboardScreen(controller: controller),
  );
}
