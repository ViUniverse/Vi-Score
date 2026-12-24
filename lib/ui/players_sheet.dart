import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../game_controller.dart';
import 'style.dart';
import 'widgets/glass_sheet.dart';
import 'widgets/pressable.dart';
import 'widgets/shake.dart';

Future<void> showPlayersSheet(
  BuildContext context,
  GameController controller,
) => showGlassSheet<void>(
  context,
  title: 'Người chơi',
  child: PlayerEditor(controller: controller),
);

/// Ô nhập tên và danh sách người chơi, dùng trong tấm trượt và lúc mới cài app.
class PlayerEditor extends StatefulWidget {
  const PlayerEditor({super.key, required this.controller});

  final GameController controller;

  @override
  State<PlayerEditor> createState() => _PlayerEditorState();
}

class _PlayerEditorState extends State<PlayerEditor> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  Player? _editing;
  String? _error;
  int _errorCount = 0;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final editing = _editing;
    final error = editing == null
        ? await widget.controller.addPlayer(_name.text)
        : await widget.controller.renamePlayer(editing, _name.text);
    if (!mounted) return;
    setState(() {
      _error = error;
      if (error == null) {
        _name.clear();
        _editing = null;
      } else {
        _errorCount++;
      }
    });
    error == null
        ? HapticFeedback.successNotification()
        : HapticFeedback.errorNotification();
    _focus.requestFocus();
  }

  void _edit(Player player) {
    HapticFeedback.selectionClick();
    setState(() {
      _editing = player;
      _error = null;
      _name.text = player.name;
    });
    _focus.requestFocus();
  }

  void _cancelEdit() => setState(() {
    _editing = null;
    _error = null;
    _name.clear();
  });

  Future<void> _remove(Player player) async {
    await widget.controller.removePlayer(player);
    if (mounted && _editing?.id == player.id) _cancelEdit();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final players = widget.controller.state.players;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _nameField(context, autofocus: players.isEmpty),
          AnimatedSize(
            duration: motion(context, quick),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _editing == null
                ? const SizedBox(width: double.infinity)
                : _meSwitch(context, _editing!),
          ),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final (index, player) in players.indexed)
                    _PlayerRow(
                      key: ValueKey(player.id),
                      player: player,
                      color: playerColor(index),
                      isMe: widget.controller.state.me?.id == player.id,
                      editing: _editing?.id == player.id,
                      onEdit: () => _edit(player),
                      onRemove: () => _remove(player),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _meSwitch(BuildContext context, Player player) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 12, 6, 0),
    child: MergeSemantics(
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Đây là tôi', style: context.body),
                Text(
                  'Nói “cộng cho tôi năm điểm” là cộng cho người này.',
                  style: context.footnote,
                ),
              ],
            ),
          ),
          CupertinoSwitch(
            value: widget.controller.state.me?.id == player.id,
            activeTrackColor: context.resolve(accent),
            onChanged: (value) =>
                widget.controller.chooseMe(value ? player : null),
          ),
        ],
      ),
    ),
  );

  Widget _nameField(BuildContext context, {required bool autofocus}) {
    final editing = _editing;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Shake(
          trigger: _errorCount == 0 ? null : _errorCount,
          child: Semantics(
            label: editing == null
                ? 'Tên người chơi mới'
                : 'Đổi tên ${editing.name}',
            child: CupertinoTextField(
              controller: _name,
              focusNode: _focus,
              autofocus: autofocus,
              maxLength: 30,
              placeholder: editing == null
                  ? 'Tên người chơi mới'
                  : 'Đổi tên ${editing.name}',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _save(),
              style: context.body,
              padding: const EdgeInsets.fromLTRB(20, 16, 4, 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(27),
                color: context.resolve(cardFill),
                border: Border.all(
                  width: 1.5,
                  color: error == null
                      ? const Color(0x00000000)
                      : context.resolve(loss),
                ),
              ),
              suffix: Row(
                children: [
                  if (editing != null)
                    CircleButton(
                      label: 'Thôi đổi tên',
                      icon: CupertinoIcons.xmark,
                      size: 40,
                      iconSize: 18,
                      onPressed: _cancelEdit,
                    ),
                  CircleButton(
                    label: editing == null ? 'Thêm' : 'Lưu tên',
                    icon: editing == null
                        ? CupertinoIcons.add
                        : CupertinoIcons.checkmark,
                    size: 40,
                    background: accent,
                    foreground: CupertinoColors.systemBackground,
                    onPressed: _save,
                  ),
                  const SizedBox(width: 5),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: motion(context, quick),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: context.footnote.copyWith(
                        color: context.resolve(loss),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Bung ra khi vừa thêm; xoá bằng nút hoặc vuốt sang trái.
class _PlayerRow extends StatefulWidget {
  const _PlayerRow({
    super.key,
    required this.player,
    required this.color,
    required this.isMe,
    required this.editing,
    required this.onEdit,
    required this.onRemove,
  });

  final Player player;
  final PlayerColor color;
  final bool isMe;
  final bool editing;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  State<_PlayerRow> createState() => _PlayerRowState();
}

class _PlayerRowState extends State<_PlayerRow>
    with SingleTickerProviderStateMixin {
  late final _presence = AnimationController(vsync: this);
  late final _size = CurvedAnimation(
    parent: _presence,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _presence.duration = motion(context, const Duration(milliseconds: 260));
    if (_presence.isDismissed) _presence.forward();
  }

  @override
  void dispose() {
    _size.dispose();
    _presence.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    await _presence.reverse();
    if (mounted) widget.onRemove();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.player.name;
    return SizeTransition(
      sizeFactor: _size,
      child: FadeTransition(
        opacity: _size,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Dismissible(
            key: ValueKey(widget.player.id),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => widget.onRemove(),
            background: DecoratedBox(
              decoration: ShapeDecoration(
                shape: rounded(24),
                color: context.resolve(CupertinoColors.systemRed),
              ),
              child: const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.only(right: 20),
                  child: Icon(
                    CupertinoIcons.delete_solid,
                    color: CupertinoColors.white,
                  ),
                ),
              ),
            ),
            child: AnimatedContainer(
              duration: motion(context, quick),
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(
                    width: 1.5,
                    color: widget.editing
                        ? context.resolve(accent)
                        : const Color(0x00000000),
                  ),
                ),
                color: context.resolve(cardFill),
              ),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: widget.isMe
                          ? 'Đổi tên $name, là bạn'
                          : 'Đổi tên $name',
                      excludeSemantics: true,
                      onTap: widget.onEdit,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onEdit,
                        child: Row(
                          spacing: 12,
                          children: [
                            _Initial(name: name, color: widget.color),
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.body,
                              ),
                            ),
                            if (widget.isMe)
                              Text(
                                'Tôi',
                                style: context.footnote.copyWith(
                                  color: context.resolve(accent),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  CircleButton(
                    label: 'Xoá $name',
                    icon: CupertinoIcons.minus,
                    size: 34,
                    iconSize: 17,
                    foreground: loss,
                    onPressed: _remove,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial({required this.name, required this.color});

  final String name;
  final PlayerColor color;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: ShapeDecoration(shape: rounded(14), gradient: color.gradient),
    child: Text(
      name.characters.first.toUpperCase(),
      textScaler: TextScaler.noScaling,
      style: context.headline.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: CupertinoColors.white,
      ),
    ),
  );
}
