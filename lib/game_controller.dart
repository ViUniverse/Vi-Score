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

  /// Câu có "tôi" đang chờ biết "tôi" là ai.
  String? _askingMe;
  bool get isAskingMe => _askingMe != null;

  /// Câu dừng trước con số, chờ nói nốt.
  String? _unfinished;

  /// Vừa hỏi người chơi, nên câu kế tiếp có thể chỉ là câu trả lời.
  bool get awaitsReply =>
      _pending != null || _askingMe != null || _unfinished != null;

  /// Việc gần nhất là một lần ghi điểm, nên "nhầm, …" là sửa lần ghi đó.
  bool _canCorrect = false;

  /// Cách nghe nhầm đã nhớ được dùng ở lần ghi gần nhất.
  Map<String, Player> _learned = const {};

  Future<void> load() => _refresh(null);

  /// [ownVoice]: biết chắc chủ máy đang ra lệnh, nên "tôi" là chủ máy.
  Future<void> runCommand(String text, {bool ownVoice = true}) async {
    final asking = _askingMe;
    if (asking != null) {
      final player = parsePlayer(text, _state.players);
      if (player != null) return chooseMe(player);
    }
    final (command, source) = _parse(text, ownVoice: ownVoice);
    switch (command) {
      case ScoreCommand():
        await _runScores(command, source);
      case WhoAmICommand():
        _ask('“Tôi” là ai?', () => _askingMe = source);
      case UndoCommand():
        await undo();
      case NewGameCommand():
        await startNewGame();
      case ReadTotalsCommand():
        final canCorrect = _canCorrect;
        _show(_totals(_state.players));
        _canCorrect = canCorrect;
      case AnswerCommand(:final accept):
        if (asking != null && !accept) {
          _show('Đã bỏ qua, chưa ghi gì.');
        } else if (_pending == null) {
          _show('Không có gì đang chờ xác nhận.', MessageTone.problem);
        } else if (accept) {
          await confirmPending();
        } else {
          await rejectPending();
        }
      case UnclearCommand(:final message, :final missesNumber):
        // Nghe hỏng một câu sửa thì câu nói lại vẫn là để sửa.
        final canCorrect = _canCorrect && isCorrection(text);
        _show(message, MessageTone.problem, () {
          _canCorrect = canCorrect;
          if (missesNumber) _unfinished = source;
        });
    }
  }

  /// Câu này có chạy được không, tính cả câu trả lời cho câu app vừa hỏi.
  bool understands(String text) =>
      _parse(text).$1 is! UnclearCommand ||
      isAskingMe && parsePlayer(text, _state.players) != null;

  /// Như [understands] nhưng không tính các câu phải đoán tên theo âm.
  bool understandsClearly(String text) => switch (_parse(text).$1) {
    UnclearCommand() => false,
    ScoreCommand(:final farFetched) => !farFetched,
    _ => true,
  };

  /// Lệnh, và cả câu đã dùng để hiểu ra lệnh đó.
  (Command, String) _parse(String text, {bool ownVoice = true}) {
    Command parse(String text) => parseCommand(
      text,
      _state.players,
      me: _state.me,
      ownVoice: ownVoice,
      nicknames: _state.nicknames,
    );
    final command = parse(text);
    final unfinished = _unfinished;
    if (command is UnclearCommand && unfinished != null) {
      final whole = '$unfinished $text';
      final completed = parse(whole);
      if (completed is! UnclearCommand) return (completed, whole);
    }
    return (command, text);
  }

  Future<void> _runScores(ScoreCommand command, String text) async {
    final pending = _pending;
    final replaces =
        command.replacesLast &&
        _canCorrect &&
        (pending == null || pending.replacesLast);
    // Bảo là sửa mà không rõ sửa gì thì hỏi, kẻo ghi chồng lên điểm cũ. Đang
    // hỏi dở thì câu mới thay cho câu đang hỏi.
    final unsure = command.replacesLast && !replaces && pending == null;
    final resolved = ScoreCommand(
      command.changes,
      replacesLast: replaces,
      guesses: command.guesses,
      learned: command.learned,
    );
    if (!command.needsConfirmation && !unsure) {
      return _record(resolved, text);
    }
    final canCorrect = _canCorrect;
    final changes = command.changes.join(', ');
    _ask(replaces ? 'Sửa lại thành $changes?' : 'Ý bạn là $changes?', () {
      _pending = resolved;
      _pendingText = text;
      _canCorrect = canCorrect && replaces;
    });
  }

  Future<void> _record(ScoreCommand command, String? text) async {
    if (command.replacesLast) await _forgetLearned();
    for (final MapEntry(key: heard, value: player) in command.guesses.entries) {
      await _store.confirmNickname(heard, player.id);
    }
    await addScores(
      command.changes,
      sourceText: text,
      replacesLast: command.replacesLast,
    );
    _learned = command.learned;
  }

  Future<void> confirmPending() async {
    final command = _pending;
    if (command == null) return;
    final text = _pendingText;
    _pending = null;
    await _record(command, text);
  }

  Future<void> rejectPending() async {
    final command = _pending;
    if (command == null) return;
    final canCorrect = _canCorrect;
    _pending = null;
    for (final MapEntry(key: heard, value: player) in command.guesses.entries) {
      await _store.forgetNickname(heard, player.id);
    }
    await _refresh(() => 'Đã bỏ qua, chưa ghi gì.');
    _canCorrect = canCorrect;
  }

  /// Ghi nhớ "tôi" là [player], rồi chạy tiếp câu đang chờ nếu có.
  Future<void> chooseMe(Player? player) async {
    final waiting = _askingMe;
    await _store.setMe(player?.id);
    await _refresh(null);
    if (waiting != null) await runCommand(waiting);
  }

  void dismissQuestion() => _show('Đã bỏ qua, chưa ghi gì.');

  /// Lần ghi bị huỷ có thể là do nhớ sai tên, nên lần sau hỏi lại từ đầu.
  Future<void> _forgetLearned() async {
    for (final MapEntry(key: heard, value: player) in _learned.entries) {
      await _store.forgetNickname(heard, player.id);
    }
    _learned = const {};
  }

  Future<void> addScores(
    List<ScoreChange> changes, {
    String? sourceText,
    bool replacesLast = false,
  }) async {
    final replaced = await _store.addScores(
      changes,
      sourceText: sourceText,
      replacesLast: replacesLast,
    );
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
      () => replaced == null
          ? _recorded(deltas)
          : '${_recorded(deltas)}, đã huỷ $replaced',
    );
    _canCorrect = true;
    _learned = const {};
  }

  /// Đông người thì bỏ bớt tổng, vì điểm đã hiện trên bảng.
  String _recorded(Map<Player, int> deltas) {
    if (deltas.length > 2 &&
        deltas.length == _state.players.length &&
        deltas.values.toSet().length == 1) {
      return 'Cả bàn ${formatDelta(deltas.values.first)}';
    }
    return [
      for (final MapEntry(key: player, value: delta) in deltas.entries)
        deltas.length > 2
            ? '${ScoreChange(player, delta)}'
            : '${ScoreChange(player, delta)} (tổng ${_state.scoreOf(player)})',
    ].join(', ');
  }

  Future<void> undo() async {
    await _forgetLearned();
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

  void _ask(String question, VoidCallback setUp) =>
      _show(question, MessageTone.question, setUp);

  /// Kết thúc việc đang chờ; [setUp] đặt việc chờ mới trước khi màn hình vẽ lại.
  void _show(
    String? message, [
    MessageTone tone = MessageTone.done,
    VoidCallback? setUp,
  ]) {
    _pending = null;
    _pendingText = null;
    _askingMe = null;
    _unfinished = null;
    _canCorrect = false;
    _message = message;
    _tone = tone;
    if (message != null) _messageCount++;
    setUp?.call();
    notifyListeners();
  }
}
