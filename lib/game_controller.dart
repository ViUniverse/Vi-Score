import 'package:flutter/foundation.dart';

import 'command/command_parser.dart';
import 'data/score_store.dart';
import 'domain/models.dart';

enum MessageTone { done, question, problem }

/// Nối câu lệnh, kho lưu và màn hình. Lệnh gõ và lệnh nói đều đi qua
/// [runCommand]; kết quả nằm trong [message].
class GameController extends ChangeNotifier {
  GameController(this._store);

  final ScoreStore _store;

  GameState _state = GameState.empty;
  GameState get state => _state;

  /// Phản hồi cho thao tác gần nhất.
  String? _message;
  String? get message => _message;

  MessageTone _tone = MessageTone.done;
  MessageTone get tone => _tone;

  /// Tăng sau mỗi phản hồi, để nhận ra hai phản hồi giống hệt nhau.
  int _messageCount = 0;
  int get messageCount => _messageCount;

  /// Lệnh phải đoán, đang chờ người chơi xác nhận.
  ScoreCommand? _pending;
  ScoreCommand? get pending => _pending;
  String? _pendingText;

  Future<void> load() => _refresh(null);

  Future<void> runCommand(String text) async {
    switch (parseCommand(text, _state.players)) {
      case final ScoreCommand command when command.needsConfirmation:
        _pending = command;
        _pendingText = text;
        _message = 'Ý bạn là ${command.changes.join(', ')}?';
        _tone = MessageTone.question;
        _messageCount++;
        notifyListeners();
      case ScoreCommand(:final changes):
        await addScores(changes, sourceText: text);
      case UndoCommand():
        await undo();
      case NewGameCommand():
        await startNewGame();
      case ReadTotalsCommand():
        _show(_totals(_state.players));
      case AnswerCommand(:final accept):
        if (_pending == null) {
          _show('Không có gì đang chờ xác nhận.', MessageTone.problem);
        } else if (accept) {
          await confirmPending();
        } else {
          rejectPending();
        }
      case UnclearCommand(:final message):
        _show(message, MessageTone.problem);
    }
  }

  Future<void> confirmPending() async {
    final command = _pending;
    if (command == null) return;
    final text = _pendingText;
    _pending = null;
    await addScores(command.changes, sourceText: text);
  }

  void rejectPending() => _show('Đã bỏ qua, chưa ghi gì.');

  Future<void> addScores(
    List<ScoreChange> changes, {
    String? sourceText,
  }) async {
    await _store.addScores(changes, sourceText: sourceText);
    // Nhắc lại cả số vừa ghi, để nghe là biết app hiểu sai.
    final deltas = <Player, int>{};
    for (final change in changes) {
      deltas.update(
        change.player,
        (delta) => delta + change.delta,
        ifAbsent: () => change.delta,
      );
    }
    await _refresh(
      () => [
        for (final MapEntry(key: player, value: delta) in deltas.entries)
          '${ScoreChange(player, delta)} (tổng ${_state.scoreOf(player)})',
      ].join(', '),
    );
  }

  Future<void> undo() async {
    final undone = await _store.undo();
    await _refresh(
      () => undone == null ? 'Không có gì để hoàn tác.' : 'Đã huỷ $undone.',
    );
  }

  Future<void> startNewGame() async {
    await _store.startNewGame();
    await _refresh(() => 'Bắt đầu ván ${_state.gameNumber}.');
  }

  /// Trả về lỗi để hiện cạnh ô nhập, hoặc null nếu thành công.
  Future<String?> addPlayer(String name) =>
      _savePlayer(name, () => _store.addPlayer(name));

  Future<String?> renamePlayer(Player player, String name) =>
      _savePlayer(name, () => _store.renamePlayer(player.id, name));

  Future<void> removePlayer(Player player) async {
    await _store.removePlayer(player.id);
    await _refresh(null);
  }

  Future<String?> _savePlayer(String name, Future<void> Function() save) async {
    if (name.trim().isEmpty) return 'Nhập tên người chơi.';
    try {
      await save();
    } on DuplicatePlayerException catch (e) {
      return 'Đã có người chơi tên ${e.name}.';
    }
    await _refresh(null);
    return null;
  }

  String _totals(Iterable<Player> players) => players.isEmpty
      ? 'Chưa có người chơi.'
      : players.map((p) => '${p.name}: ${_state.scoreOf(p)}').join(', ');

  Future<void> _refresh(String Function()? message) async {
    _state = await _store.load();
    _show(message?.call());
  }

  void _show(String? message, [MessageTone tone = MessageTone.done]) {
    _pending = null;
    _pendingText = null;
    _message = message;
    _tone = tone;
    if (message != null) _messageCount++;
    notifyListeners();
  }
}
