import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../game_controller.dart';
import '../speech/voice_controller.dart';
import '../speech/wake_phrase.dart';
import 'players_sheet.dart';
import 'voice_settings_screen.dart';

class ScoreboardScreen extends StatelessWidget {
  const ScoreboardScreen({
    super.key,
    required this.controller,
    required this.voice,
  });

  final GameController controller;
  final VoiceController voice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, voice]),
    builder: (context, _) {
      final state = controller.state;
      return Scaffold(
        appBar: AppBar(
          title: Text('Ván ${state.gameNumber}'),
          actions: [
            IconButton(
              tooltip: 'Hoàn tác',
              icon: const Icon(Icons.undo),
              onPressed: state.canUndo ? controller.undo : null,
            ),
            IconButton(
              tooltip: 'Ván mới',
              icon: const Icon(Icons.restart_alt),
              onPressed: state.players.isEmpty ? null : controller.startNewGame,
            ),
            IconButton(
              tooltip: 'Người chơi',
              icon: const Icon(Icons.group),
              onPressed: () => showPlayersSheet(context, controller),
            ),
            IconButton(
              tooltip: 'Giọng của tôi',
              icon: Icon(
                voice.settings.filtersVoice
                    ? Icons.record_voice_over
                    : Icons.record_voice_over_outlined,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VoiceSettingsScreen(voice: voice),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: state.players.isEmpty
              ? _NoPlayers(controller: controller)
              : Column(
                  children: [
                    Expanded(child: _ScoreList(controller: controller)),
                    _CommandBar(controller: controller, voice: voice),
                  ],
                ),
        ),
      );
    },
  );
}

class _NoPlayers extends StatelessWidget {
  const _NoPlayers({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        Text(
          'Chưa có người chơi',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        FilledButton.icon(
          icon: const Icon(Icons.person_add),
          label: const Text('Thêm người chơi'),
          onPressed: () => showPlayersSheet(context, controller),
        ),
      ],
    ),
  );
}

class _ScoreList extends StatelessWidget {
  const _ScoreList({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final scores = state.players.map(state.scoreOf);
    final top = scores.reduce((a, b) => a > b ? a : b);
    final hasLeader = scores.any((s) => s != top);
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: state.players.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final player = state.players[index];
        final score = state.scoreOf(player);
        return _ScoreCard(
          key: ValueKey(player.id),
          player: player,
          score: score,
          leading: hasLeader && score == top,
          onChange: (delta) =>
              controller.addScores([ScoreChange(player, delta)]),
        );
      },
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    super.key,
    required this.player,
    required this.score,
    required this.leading,
    required this.onChange,
  });

  final Player player;
  final int score;
  final bool leading;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: leading ? colors.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                player.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$score',
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Trừ 1 cho ${player.name}',
              icon: const Icon(Icons.remove),
              onPressed: () => onChange(-1),
            ),
            IconButton(
              tooltip: 'Cộng 1 cho ${player.name}',
              icon: const Icon(Icons.add),
              onPressed: () => onChange(1),
            ),
          ],
        ),
      ),
    );
  }
}

/// Phản hồi của lệnh gần nhất, nút nói và ô gõ lệnh.
class _CommandBar extends StatefulWidget {
  const _CommandBar({required this.controller, required this.voice});

  final GameController controller;
  final VoiceController voice;

  @override
  State<_CommandBar> createState() => _CommandBarState();
}

class _CommandBarState extends State<_CommandBar> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: widget.voice.onAppHidden);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    _focus.requestFocus();
    widget.controller.runCommand(text);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final voice = widget.voice;
    // Khi đang nghe chỉ giữ lại câu hỏi đang chờ trả lời.
    final message =
        voice.status == VoiceStatus.idle || controller.pending != null
        ? controller.message
        : null;
    final note = voice.note;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (note != null)
              Text(
                note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            if (message != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            if (controller.pending != null)
              Row(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: controller.confirmPending,
                    child: const Text('Đúng, ghi điểm'),
                  ),
                  TextButton(
                    onPressed: controller.rejectPending,
                    child: const Text('Không phải'),
                  ),
                ],
              ),
            // Đang gõ thì nhường chỗ cho bảng điểm.
            if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
              _HandsFreeSwitch(voice: voice),
              _MicButton(voice: voice),
            ],
            TextField(
              controller: _input,
              focusNode: _focus,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: 'Gõ lệnh',
                hintText: 'Linh cộng năm, Nam trừ hai',
                suffixIcon: IconButton(
                  tooltip: 'Gửi lệnh',
                  icon: const Icon(Icons.send),
                  onPressed: _submit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HandsFreeSwitch extends StatelessWidget {
  const _HandsFreeSwitch({required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    title: const Text('Nghe suốt ván'),
    subtitle: const Text('Ví dụ: "$wakePhrase, Linh cộng năm"'),
    value: voice.handsFree,
    onChanged: voice.handsFree || voice.status == VoiceStatus.idle
        ? (on) => on ? voice.startHandsFree() : voice.stopHandsFree()
        : null,
  );
}

class _MicButton extends StatelessWidget {
  const _MicButton({required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (voice.status) {
      VoiceStatus.idle when voice.handsFree => (Icons.mic, 'Nói không cần gọi'),
      VoiceStatus.idle => (Icons.mic, 'Bấm để nói'),
      VoiceStatus.listening when voice.handsFree => (
        Icons.hearing,
        'Đang chờ lệnh',
      ),
      VoiceStatus.listening => (Icons.stop, 'Đang nghe, bấm khi nói xong'),
      VoiceStatus.recognizing => (Icons.hourglass_empty, 'Đang xử lý'),
    };
    final colors = Theme.of(context).colorScheme;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        backgroundColor: voice.status == VoiceStatus.listening
            ? colors.error
            : null,
        foregroundColor: voice.status == VoiceStatus.listening
            ? colors.onError
            : null,
      ),
      onPressed: voice.status == VoiceStatus.recognizing ? null : voice.toggle,
      icon: Icon(icon),
      label: Text(label),
    );
  }
}
