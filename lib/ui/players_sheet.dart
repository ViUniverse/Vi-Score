import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../game_controller.dart';

Future<void> showPlayersSheet(
  BuildContext context,
  GameController controller,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PlayersSheet(controller: controller),
);

class _PlayersSheet extends StatefulWidget {
  const _PlayersSheet({required this.controller});

  final GameController controller;

  @override
  State<_PlayersSheet> createState() => _PlayersSheetState();
}

class _PlayersSheetState extends State<_PlayersSheet> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  Player? _editing;
  String? _error;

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
      }
    });
    _focus.requestFocus();
  }

  void _edit(Player player) {
    setState(() {
      _editing = player;
      _error = null;
      _name.text = player.name;
    });
    _focus.requestFocus();
  }

  Future<void> _remove(Player player) async {
    await widget.controller.removePlayer(player);
    if (!mounted || _editing?.id != player.id) return;
    setState(() {
      _editing = null;
      _name.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      0,
      16,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          focusNode: _focus,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: _editing == null
                ? 'Tên người chơi mới'
                : 'Đổi tên ${_editing!.name}',
            errorText: _error,
            suffixIcon: IconButton(
              tooltip: _editing == null ? 'Thêm' : 'Lưu tên',
              icon: Icon(_editing == null ? Icons.person_add : Icons.check),
              onPressed: _save,
            ),
          ),
        ),
        Flexible(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => ListView(
              shrinkWrap: true,
              children: [
                for (final player in widget.controller.state.players)
                  ListTile(
                    key: ValueKey(player.id),
                    contentPadding: EdgeInsets.zero,
                    title: Text(player.name),
                    onTap: () => _edit(player),
                    trailing: IconButton(
                      tooltip: 'Xoá ${player.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _remove(player),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
