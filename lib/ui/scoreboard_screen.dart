import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';

import '../domain/models.dart';
import '../game_controller.dart';
import '../speech/voice_controller.dart';
import 'command_dock.dart';
import 'players_sheet.dart';
import 'score_tile.dart';
import 'style.dart';
import 'voice_settings_screen.dart';
import 'widgets/ambient.dart';
import 'widgets/glass.dart';
import 'widgets/pressable.dart';

class ScoreboardScreen extends StatefulWidget {
  const ScoreboardScreen({
    super.key,
    required this.controller,
    required this.voice,
  });

  final GameController controller;
  final VoiceController voice;

  @override
  State<ScoreboardScreen> createState() => _ScoreboardScreenState();
}

class _ScoreboardScreenState extends State<ScoreboardScreen> {
  static const _barHeight = 64.0;

  /// Bảng điểm cuộn bên dưới khung lệnh nên phải chừa đúng chiều cao của nó.
  double _dockHeight = 170;

  /// Chiều cao lúc khung lệnh gọn nhất. Thẻ điểm tính theo số này để không co
  /// giãn mỗi khi phản hồi dài thêm một dòng.
  double _restingDockHeight = 170;

  void _onDockHeight(double height) => setState(() {
    _dockHeight = height;
    _restingDockHeight = math.min(_restingDockHeight, height);
  });

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final voice = widget.voice;
    return CupertinoPageScaffold(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, voice]),
        builder: (context, _) {
          final state = controller.state;
          final empty = state.players.isEmpty;
          final top = MediaQuery.paddingOf(context).top + _barHeight;
          return Ambient(
            step: controller.messageCount,
            colors: [
              if (empty) playerColor(0).bright,
              for (var i = 0; i < math.min(4, state.players.length); i++)
                playerColor(i).bright,
            ],
            child: BackdropGroup(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: empty
                        ? _NoPlayers(controller: controller)
                        : _FadeUnderBar(
                            height: top,
                            child: _ScoreGrid(
                              controller: controller,
                              top: top + 6,
                              dockHeight: _dockHeight,
                              restingDockHeight: _restingDockHeight,
                            ),
                          ),
                  ),
                  SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: _barHeight,
                      child: _TopBar(controller: controller, voice: voice),
                    ),
                  ),
                  if (!empty)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: _MeasureHeight(
                        onChanged: _onDockHeight,
                        child: CommandDock(
                          controller: controller,
                          voice: voice,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Thẻ điểm cuộn lên thì mờ dần dưới thanh trên cùng.
class _FadeUnderBar extends StatelessWidget {
  const _FadeUnderBar({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (area) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Color(0x00000000), Color(0xFF000000)],
      stops: [height * 0.55 / area.height, height / area.height],
    ).createShader(area),
    child: child,
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller, required this.voice});

  final GameController controller;
  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Semantics(
                header: true,
                child: AnimatedSwitcher(
                  duration: motion(context, const Duration(milliseconds: 360)),
                  child: Text(
                    'Ván ${state.gameNumber}',
                    key: ValueKey(state.gameNumber),
                    style: context.title,
                  ),
                ),
              ),
            ),
          ),
          Glass(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleButton(
                  label: 'Ván mới',
                  icon: CupertinoIcons.arrow_counterclockwise,
                  onPressed: state.players.isEmpty
                      ? null
                      : controller.startNewGame,
                ),
              ],
            ),
          ),
          Glass(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleButton(
                  label: 'Người chơi',
                  icon: CupertinoIcons.person_2,
                  onPressed: () => showPlayersSheet(context, controller),
                ),
                CircleButton(
                  label: 'Giọng của tôi',
                  icon: voice.settings.filtersVoice
                      ? CupertinoIcons.person_crop_circle_fill
                      : CupertinoIcons.waveform,
                  onPressed: () => Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => VoiceSettingsScreen(voice: voice),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoPlayers extends StatelessWidget {
  const _NoPlayers({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 24,
        children: [
          Text(
            'Chưa có\nngười chơi',
            textAlign: TextAlign.center,
            style: context.title,
          ),
          PillButton(
            text: 'Thêm người chơi',
            icon: CupertinoIcons.add,
            onPressed: () => showPlayersSheet(context, controller),
          ),
        ],
      ),
    ),
  );
}

/// Đến 3 người thì mỗi người một hàng, đông hơn thì hai cột. Thẻ cao vừa đủ
/// lấp màn hình để số càng to càng tốt.
class _ScoreGrid extends StatelessWidget {
  const _ScoreGrid({
    required this.controller,
    required this.top,
    required this.dockHeight,
    required this.restingDockHeight,
  });

  static const _gap = 8.0;

  final GameController controller;
  final double top;
  final double dockHeight;
  final double restingDockHeight;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final players = state.players;
    final scores = players.map(state.scoreOf);
    final best = scores.reduce(math.max);
    final hasLeader = scores.any((s) => s != best);
    final columns = players.length <= 3 ? 1 : 2;
    final rows = (players.length / columns).ceil();
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    // Hàng cuối kéo màu xuống sau khung lệnh, để kính có hình mà khúc xạ.
    Widget tile(int index, double height, double tail) => _Entrance(
      key: ValueKey(players[index].id),
      order: index,
      child: ScoreTile(
        player: players[index],
        color: playerColor(index),
        score: state.scoreOf(players[index]),
        gameNumber: state.gameNumber,
        leading: hasLeader && state.scoreOf(players[index]) == best,
        height: height,
        tail: tail,
        onChange: (delta) =>
            controller.addScores([ScoreChange(players[index], delta)]),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - top - restingDockHeight - _gap * rows;
        final least = (columns == 1 ? 128.0 : 176.0) * math.max(1.0, textScale);
        final height = math.max(least, room / rows);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            _gap,
            top,
            _gap,
            _gap + dockHeight - restingDockHeight,
          ),
          child: Column(
            spacing: _gap,
            children: [
              for (var row = 0; row < rows; row++)
                Row(
                  spacing: _gap,
                  children: [
                    for (
                      var i = row * columns;
                      i < math.min((row + 1) * columns, players.length);
                      i++
                    )
                      Expanded(
                        child: tile(
                          i,
                          height,
                          row == rows - 1 ? restingDockHeight : 0,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Lần đầu hiện ra, các thẻ nảy lên lần lượt.
class _Entrance extends StatelessWidget {
  const _Entrance({super.key, required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = math.min(order, 6) * 0.08;
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: motion(context, const Duration(milliseconds: 900)),
      curve: Interval(delay, delay + 0.5, curve: spring),
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 60 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onChanged, required super.child});

  final ValueChanged<double> onChanged;

  @override
  _RenderMeasureHeight createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onChanged);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasureHeight object) =>
      object.onChanged = onChanged;
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onChanged);

  ValueChanged<double> onChanged;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onChanged(height);
    });
  }
}
