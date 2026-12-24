import '../domain/models.dart';
import 'vietnamese_number.dart';
import 'vietnamese_sound.dart';
import 'vietnamese_text.dart';

sealed class Command {
  const Command();
}

class ScoreCommand extends Command {
  const ScoreCommand(
    this.changes, {
    this.needsConfirmation = false,
    this.replacesLast = false,
    this.farFetched = false,
    this.guesses = const {},
    this.learned = const {},
  });

  final List<ScoreChange> changes;

  /// Đã phải đoán tên hoặc số, nên hỏi lại trước khi ghi.
  final bool needsConfirmation;

  /// Người chơi nói "nhầm, …": thay cho lần ghi vừa rồi.
  final bool replacesLast;

  /// Phải bỏ qua từ lạ hoặc đoán tên theo âm mới hiểu được.
  final bool farFetched;

  /// Chữ nghe được và người chơi được đoán theo âm, để nhớ khi người chơi xác
  /// nhận.
  final Map<String, Player> guesses;

  /// Các cách nghe nhầm đã nhớ được dùng trong câu này.
  final Map<String, Player> learned;
}

class UndoCommand extends Command {
  const UndoCommand();
}

class ReadTotalsCommand extends Command {
  const ReadTotalsCommand();
}

class NewGameCommand extends Command {
  const NewGameCommand();
}

/// Câu có "tôi" mà chưa biết "tôi" là người chơi nào.
class WhoAmICommand extends Command {
  const WhoAmICommand();
}

/// Trả lời câu app vừa hỏi lại.
class AnswerCommand extends Command {
  const AnswerCommand({required this.accept});

  final bool accept;
}

/// Không hiểu chắc chắn. Không được ghi gì, kể cả phần nghe rõ trong câu,
/// để người chơi nói lại cả câu mà không bị ghi hai lần.
class UnclearCommand extends Command {
  const UnclearCommand(this.message, {this.missesNumber = false});

  final String message;

  /// Câu dừng ngay trước con số, nên chỉ cần nói nốt số.
  final bool missesNumber;
}

const _fixedCommands = <String, Command>{
  'hoan tac': UndoCommand(),
  'hoang tac': UndoCommand(),
  'tong diem': ReadTotalsCommand(),
  'doc diem': ReadTotalsCommand(),
  'xem diem': ReadTotalsCommand(),
  'van moi': NewGameCommand(),
  'choi van moi': NewGameCommand(),
  'bat dau van moi': NewGameCommand(),
  'dung': AnswerCommand(accept: true),
  'dung roi': AnswerCommand(accept: true),
  'dung vay': AnswerCommand(accept: true),
  'sai': AnswerCommand(accept: false),
  'sai roi': AnswerCommand(accept: false),
  'khong': AnswerCommand(accept: false),
  'khong phai': AnswerCommand(accept: false),
  'nham': AnswerCommand(accept: false),
  'nham roi': AnswerCommand(accept: false),
};

Set<String> _keys(String words) => words.split(' ').map(toneKey).toSet();

List<List<String>> _phrases(List<String> phrases) =>
    [for (final phrase in phrases) toneKey(phrase).split(' ')]
      ..sort((a, b) => b.length.compareTo(a.length));

// Chỉ những từ này được bỏ qua. Từ lạ khác làm cả câu không hợp lệ, vì nó có
// thể là một phần của tên hoặc số.
final _beforeName = _keys(
  // Model hay tự thêm "việt" vào trước tên Nam.
  'ừ à ờ ê này thì là và rồi còn cho anh chị em bạn việt',
);
final _hesitations = _keys('ừ à ờ ừm');
final _beforeOperator = _keys('được bị thì là');
final _beforeNumber = _keys('thêm');
final _afterNumber = _keys('điểm nhé nha nhá đi ạ nữa rồi thôi');

/// Từ model hay tự thêm vào sau số.
final _strayAfterNumber = _keys('phút ca biển');

final _pronouns = _keys('tôi mình tớ tao');
final _answerFillers = _keys('tôi mình tớ tao là tên việt ạ nhé');
final _negations = _keys('không chưa chẳng đừng chả');
final _joiners = _keys('và với cùng');
final _towards = _keys('cho của vào');

final _everyone = _phrases([
  for (final group in ['bàn', 'nhà', 'nhóm', 'hội', 'đám', 'lũ']) 'cả $group',
  'mọi người',
  'tất cả',
  'tất cả mọi người',
  'mỗi người',
]);
final _others = _phrases([
  for (final who in ['', 'những người ', 'mấy người ', 'mấy đứa ', 'tất cả '])
    '${who}còn lại',
  'những người khác',
  'mấy người kia',
  'mấy đứa kia',
]);
final _each = _phrases(['mỗi người', 'mỗi đứa', 'đều', 'cùng']);
final _corrections = _phrases([
  'nhầm',
  'nhầm rồi',
  'nói nhầm',
  'nghe nhầm',
  'sửa',
  'sửa lại',
  'sửa thành',
  'không phải',
  'à không',
  'ý tôi là',
  'ý mình là',
  'ý là',
]);

const _plusMisheard = {'tong', 'cung'};
const _minusMisheard = {'chu', 'chua', 'tro'};

/// Lời nói thường. Không kèm chữ "điểm" thì có thể là chuyện khác, ví dụ
/// "Nam thắng hai" ván, nên phải hỏi lại.
final _loosePlus = _keys('được ăn thắng thêm tháng');
final _looseMinus = _keys('mất thua bị');

/// Động từ đứng đầu câu: "ghi cho Nam năm điểm", "phạt Nam hai điểm".
final _leadingPlus = _keys('thêm ghi tặng cho');
final _leadingMinus = _keys('phạt');

/// "Hùng trả Nam năm điểm".
final _gives = _keys('trả đưa chuyển nộp chung');
final _givesMisheard = _keys('chả trà');
final _winsFrom = _keys('ăn thắng an anh');
final _losesTo = _keys('thua cho');

/// Hai cách hiểu có chi phí chênh nhau ít hơn mức này thì coi là mơ hồ.
const _ambiguityMargin = 5;
const _maxTokens = 80;
const _maxQuotedWords = 8;
const _maxAlternatives = 6;

const _guessCost = 50;
const _skipWordCost = 40;

/// Cách nghe nhầm được xác nhận đủ chừng này lần thì thôi hỏi lại.
const trustedAfter = 3;

/// Tạm thay cho "tôi" khi chưa biết đó là ai.
const _unknownMe = Player(id: '', name: 'Bạn');

bool _isHesitation(List<Token> tokens) =>
    tokens.every((t) => _hesitations.contains(t.key));

/// Câu rỗng hoặc chỉ có tiếng ừ, à.
bool isHesitation(String text) => _isHesitation(tokenize(text));

/// Số từ mở đầu báo rằng câu này sửa lần ghi trước, 0 nếu không phải.
int _correctionLength(List<Token> tokens) {
  for (var start = 0; start < tokens.length; start++) {
    for (final phrase in _corrections) {
      if (_startsWith(tokens, start, phrase)) return start + phrase.length;
    }
    if (!_hesitations.contains(tokens[start].key)) return 0;
  }
  return 0;
}

bool _startsWith(List<Token> tokens, int start, List<String> phrase) {
  if (start + phrase.length > tokens.length) return false;
  for (var i = 0; i < phrase.length; i++) {
    if (tokens[start + i].key != phrase[i]) return false;
  }
  return true;
}

/// Câu bắt đầu bằng "nhầm", "sửa lại"…
bool isCorrection(String text) => _correctionLength(tokenize(text)) > 0;

/// Hiểu một câu lệnh tiếng Việt với danh sách người chơi cho trước.
///
/// Câu được chia thành chuỗi các mẫu như [tên][cộng|trừ][số] phủ kín mọi từ,
/// rồi chọn cách chia ít phải đoán nhất. Nhờ vậy "năm" cuối một số không nuốt
/// mất người chơi tên Nam ở lệnh kế tiếp.
///
/// [me] là người chơi tự xưng "tôi"; nếu không chắc chủ máy đang nói
/// ([ownVoice]) thì câu có "tôi" phải hỏi lại. [nicknames] là các cách nghe
/// nhầm đã được xác nhận.
Command parseCommand(
  String text,
  List<Player> players, {
  Player? me,
  bool ownVoice = false,
  Nicknames nicknames = const {},
}) {
  final tokens = tokenize(text);
  // Đoạn im lặng thường bị model chép thành "ừ".
  if (_isHesitation(tokens)) {
    return const UnclearCommand('Chưa nghe thấy gì.');
  }
  if (tokens.length > _maxTokens) {
    return const UnclearCommand('Câu dài quá, nói từng lệnh ngắn nhé.');
  }

  // Bỏ dấu thì "đừng" trùng với "đúng" nhưng nghĩa ngược lại.
  if (tokens.first.key == toneKey('đừng')) {
    return const AnswerCommand(accept: false);
  }
  final fixed = _fixedCommands[tokens.map((t) => t.stripped).join(' ')];
  if (fixed != null) return fixed;

  final corrected = _correctionLength(tokens);
  final rest = tokens.sublist(corrected);
  if (rest.isEmpty) return const AnswerCommand(accept: false);
  return _ScoreParser(
    rest,
    players,
    me: me,
    ownVoice: ownVoice,
    nicknames: nicknames,
  ).parse(replacesLast: corrected > 0);
}

/// Người chơi được gọi tên trong câu trả lời cho "tôi là ai", ví dụ "Nam" hoặc
/// "tôi là Nam". Null nếu không đúng một người.
Player? parsePlayer(String text, List<Player> players) {
  final heard = [
    for (final t in tokenize(text))
      if (!_answerFillers.contains(t.key)) t,
  ];
  final key = heard.map((t) => t.key).join(' ');
  final stripped = heard.map((t) => t.stripped).join(' ');
  final names = players.map(_PlayerName.new);
  final matches = names.where((n) => n.key == key).toList();
  if (matches.isEmpty) {
    matches.addAll(names.where((n) => n.stripped == stripped));
  }
  return matches.length == 1 ? matches.single.player : null;
}

class _NameMatch {
  const _NameMatch(
    this.player,
    this.cost, {
    this.uncertain = false,
    this.guessed = false,
    this.learned = false,
  });

  final Player player;
  final int cost;
  final bool uncertain;
  final bool guessed;
  final bool learned;
}

enum _Who { players, everyone, others }

/// Những người được nhắc tới, và vị trí ngay sau đó.
class _Subject {
  const _Subject(
    this.who,
    this.end, {
    this.players = const [],
    this.doubt = _Doubt.none,
  });

  final _Who who;
  final int end;
  final List<Player> players;
  final _Doubt doubt;
}

/// Những gì đã phải đoán để có một cách hiểu.
class _Doubt {
  const _Doubt(
    this.cost, {
    this.uncertain = false,
    this.usesMe = false,
    this.guesses = const {},
    this.learned = const {},
  });

  static const none = _Doubt(0);

  final int cost;
  final bool uncertain;
  final bool usesMe;
  final Map<String, Player> guesses;
  final Map<String, Player> learned;

  _Doubt operator +(_Doubt other) => _Doubt(
    cost + other.cost,
    uncertain: uncertain || other.uncertain,
    usesMe: usesMe || other.usesMe,
    guesses: {...guesses, ...other.guesses},
    learned: {...learned, ...other.learned},
  );
}

class _Change {
  const _Change(this.who, this.players, this.delta);

  final _Who who;
  final List<Player> players;
  final int delta;

  String get id => '${who.name}:${players.map((p) => p.id).join('+')}:$delta';
}

/// Một mẫu câu đã khớp từ đầu tới [end].
class _Clause {
  const _Clause(this.changes, this.end, this.doubt);

  final List<_Change> changes;
  final int end;
  final _Doubt doubt;
}

class _Reading {
  const _Reading(this.changes, this.doubt);

  static const end = _Reading([], _Doubt.none);

  final List<_Change> changes;
  final _Doubt doubt;

  int get cost => doubt.cost;
}

class _PlayerName {
  _PlayerName(this.player)
    : key = toneKey(player.name),
      stripped = stripMarks(normalize(player.name));

  final Player player;
  final String key;
  final String stripped;

  bool get hasManyWords => key.contains(' ');
  int get wordCount => key.split(' ').length;
}

class _ScoreParser {
  _ScoreParser(
    this.tokens,
    this.players, {
    required this.me,
    required this.ownVoice,
    required this.nicknames,
  }) : names = players.map(_PlayerName.new).toList() {
    maxNameTokens = names.fold(
      1,
      (max, n) => n.wordCount > max ? n.wordCount : max,
    );
  }

  final List<Token> tokens;
  final List<Player> players;
  final Player? me;
  final bool ownVoice;
  final Nicknames nicknames;
  final List<_PlayerName> names;
  late final int maxNameTokens;
  final _memo = <int, List<_Reading>>{};
  final _names = <(int, int), List<_NameMatch>>{};

  Command parse({required bool replacesLast}) {
    final readings = <String, (List<ScoreChange>, _Doubt)>{};
    void collect(int start, _Doubt extra) {
      for (final reading in _readFrom(start)) {
        final changes = _resolve(reading.changes);
        if (changes == null) continue;
        final doubt = reading.doubt + extra;
        // Đã bỏ qua một từ thì không đoán thêm tên nữa.
        if (extra.cost > 0 && doubt.guesses.isNotEmpty) continue;
        final id = changes.map((c) => '${c.player.id}:${c.delta}').join('|');
        final previous = readings[id];
        if (previous == null || doubt.cost < previous.$2.cost) {
          readings[id] = (changes, doubt);
        }
      }
    }

    collect(0, _Doubt.none);
    // Model hay thêm một từ lạ vào đầu câu, ví dụ "dự Thảo trừ hai".
    if (readings.isEmpty && tokens.length > 1 && _isStray(tokens.first)) {
      collect(1, const _Doubt(_skipWordCost, uncertain: true));
    }
    if (readings.isEmpty) {
      final last = _operatorAt(tokens.length - 1);
      return UnclearCommand(
        _explain(),
        missesNumber: last != null && last.cost < 30 && !last.loose,
      );
    }

    final sorted = readings.values.toList()
      ..sort((a, b) => a.$2.cost.compareTo(b.$2.cost));
    final (changes, doubt) = sorted.first;
    if (sorted.length > 1 &&
        sorted[1].$2.cost - doubt.cost < _ambiguityMargin) {
      return UnclearCommand(
        'Chưa rõ: ${changes.join(', ')} hay ${sorted[1].$1.join(', ')}?',
      );
    }
    if (doubt.usesMe && me == null) return const WhoAmICommand();
    return ScoreCommand(
      changes,
      needsConfirmation: doubt.uncertain || doubt.usesMe && !ownVoice,
      replacesLast: replacesLast,
      farFetched: doubt.guesses.isNotEmpty || doubt.cost >= _skipWordCost,
      guesses: doubt.guesses,
      learned: doubt.learned,
    );
  }

  /// Thay "cả bàn", "còn lại" bằng người chơi cụ thể. Null nếu không rõ là ai.
  List<ScoreChange>? _resolve(List<_Change> changes) {
    final named = {for (final c in changes) ...c.players};
    if (changes.where((c) => c.who == _Who.others).length > 1) return null;
    final result = <ScoreChange>[];
    for (final change in changes) {
      final who = switch (change.who) {
        _Who.players => change.players,
        _Who.everyone => players,
        _Who.others =>
          named.isEmpty
              ? const <Player>[]
              : [
                  for (final p in players)
                    if (!named.contains(p)) p,
                ],
      };
      if (who.isEmpty) return null;
      result.addAll([for (final p in who) ScoreChange(p, change.delta)]);
    }
    return result;
  }

  /// Các cách hiểu từ vị trí [start] đến hết câu, tốt nhất đứng đầu.
  List<_Reading> _readFrom(int start) {
    if (start == tokens.length) return const [_Reading.end];
    final cached = _memo[start];
    if (cached != null) return cached;

    final found = <String, _Reading>{};
    for (final from in _skip(start, _beforeName)) {
      for (final clause in _clausesFrom(from)) {
        for (final (next, stray) in _endings(clause.end)) {
          for (final rest in _readFrom(next)) {
            final reading = _Reading(
              [...clause.changes, ...rest.changes],
              clause.doubt +
                  stray +
                  _Doubt(from - start + next - clause.end) +
                  rest.doubt,
            );
            final id = reading.changes.map((c) => c.id).join('|');
            final previous = found[id];
            if (previous == null || reading.cost < previous.cost) {
              found[id] = reading;
            }
          }
        }
      }
    }
    final sorted = found.values.toList()
      ..sort((a, b) => a.cost.compareTo(b.cost));
    return _memo[start] = sorted.take(_maxAlternatives).toList();
  }

  Iterable<(int, _Doubt)> _endings(int end) sync* {
    for (final next in _skip(end, _afterNumber)) {
      yield (next, _Doubt.none);
      if (next < tokens.length &&
          next == tokens.length - 1 &&
          _strayAfterNumber.contains(tokens[next].key)) {
        yield (next + 1, const _Doubt(_skipWordCost, uncertain: true));
      }
    }
  }

  Iterable<_Clause> _clausesFrom(int start) sync* {
    yield* _subjectFirst(start);
    yield* _operatorFirst(start);
  }

  /// "Nam cộng năm", "cả bàn trừ hai", "Hùng trả Nam năm điểm".
  Iterable<_Clause> _subjectFirst(int start) sync* {
    for (final subject in _subjectsFrom(start)) {
      for (final opAt in _skip(subject.end, _beforeOperator)) {
        final op = _operatorAt(opAt);
        if (op == null) continue;
        for (final numberStart in _skip(opAt + 1, _beforeNumber)) {
          for (final (end, number) in _numbersFrom(numberStart)) {
            yield _Clause(
              [_Change(subject.who, subject.players, op.sign * number.value)],
              end,
              subject.doubt +
                  _Doubt(
                    op.cost +
                        number.cost +
                        (opAt - subject.end) +
                        (numberStart - opAt - 1),
                    uncertain:
                        op.uncertain ||
                        number.uncertain ||
                        op.loose && !_saysPoints(end),
                  ),
            );
          }
        }
      }
      yield* _transfers(subject);
    }
  }

  /// Điểm chuyển từ người này sang người kia.
  Iterable<_Clause> _transfers(_Subject giver) sync* {
    if (giver.players.length != 1 || giver.end >= tokens.length) return;
    final verb = tokens[giver.end].key;
    final (sign, clear) = switch (verb) {
      _ when _gives.contains(verb) => (-1, true),
      _ when _givesMisheard.contains(verb) => (-1, false),
      _ when _losesTo.contains(verb) => (-1, false),
      _ when _winsFrom.contains(verb) => (1, false),
      _ => (0, false),
    };
    if (sign == 0) return;
    for (final from in _skip(giver.end + 1, _towards)) {
      for (final other in _subjectsFrom(from)) {
        if (other.players.length != 1 ||
            other.players.first == giver.players.first ||
            // "Đi cho Hùng mười điểm" không phải là Linh cho Hùng.
            !_gives.contains(verb) &&
                !_givesMisheard.contains(verb) &&
                (giver.doubt.guesses.isNotEmpty ||
                    other.doubt.guesses.isNotEmpty)) {
          continue;
        }
        for (final (end, number) in _numbersFrom(other.end)) {
          yield _Clause(
            [
              _Change(_Who.players, giver.players, sign * number.value),
              _Change(_Who.players, other.players, -sign * number.value),
            ],
            end,
            giver.doubt +
                other.doubt +
                _Doubt(
                  number.cost + from - giver.end - 1,
                  uncertain: number.uncertain || !clear || !_saysPoints(end),
                ),
          );
        }
      }
    }
  }

  /// "Cộng cho Nam năm điểm" hoặc "cộng năm điểm cho Nam".
  Iterable<_Clause> _operatorFirst(int start) sync* {
    // "Tổng cộng" là "cộng" bị model thêm chữ.
    final opAt =
        tokens[start].stripped == 'tong' &&
            start + 1 < tokens.length &&
            tokens[start + 1].stripped == 'cong'
        ? start + 1
        : start;
    final op = _leadingOperatorAt(opAt);
    if (op == null) return;
    for (final from in _skip(opAt + 1, _beforeNumber)) {
      final before = _Doubt(
        op.cost + from - start - 1,
        uncertain: op.uncertain,
      );
      for (final to in _skip(from, _towards)) {
        for (final subject in _subjectsFrom(to)) {
          for (final numberStart in _skip(subject.end, _beforeNumber)) {
            for (final (end, number) in _numbersFrom(numberStart)) {
              yield _Clause(
                [_Change(subject.who, subject.players, op.sign * number.value)],
                end,
                before +
                    subject.doubt +
                    _Doubt(
                      number.cost + numberStart - subject.end,
                      uncertain:
                          number.uncertain || op.loose && !_saysPoints(end),
                    ),
              );
            }
          }
        }
      }
      for (final (numberEnd, number) in _numbersFrom(from)) {
        for (final next in _skip(numberEnd, _afterNumber)) {
          // Thiếu "cho" thì có thể là lệnh của người kế tiếp:
          // "… trừ hai, Nam cộng năm".
          if (next >= tokens.length || !_towards.contains(tokens[next].key)) {
            continue;
          }
          for (final subject in _subjectsFrom(next + 1)) {
            yield _Clause(
              [_Change(subject.who, subject.players, op.sign * number.value)],
              subject.end,
              before +
                  subject.doubt +
                  _Doubt(
                    number.cost + next - numberEnd,
                    uncertain:
                        number.uncertain || op.loose && !_saysPoints(numberEnd),
                  ),
            );
          }
        }
      }
    }
  }

  bool _saysPoints(int at) =>
      at < tokens.length && tokens[at].stripped == 'diem';

  Iterable<_Subject> _subjectsFrom(int start) sync* {
    if (start >= tokens.length) return;
    for (final (phrases, who) in [
      (_everyone, _Who.everyone),
      (_others, _Who.others),
    ]) {
      for (final phrase in phrases) {
        if (!_startsWith(tokens, start, phrase)) continue;
        yield* _withEach(_Subject(who, start + phrase.length));
        break;
      }
    }
    for (final one in _oneFrom(start)) {
      yield one;
      yield* _withMore(one);
    }
  }

  /// Danh sách từ hai người trở lên.
  Iterable<_Subject> _withMore(_Subject first) sync* {
    if (first.end >= tokens.length) return;
    final joined = _joiners.contains(tokens[first.end].key);
    for (final next in _oneFrom(joined ? first.end + 1 : first.end)) {
      if (first.players.contains(next.players.single)) continue;
      // Không có "và" thì hai tên liền nhau có thể là một tên lạ.
      if (!joined &&
          (next.doubt.guesses.isNotEmpty || first.doubt.guesses.isNotEmpty)) {
        continue;
      }
      final both = _Subject(
        _Who.players,
        next.end,
        players: [...first.players, ...next.players],
        doubt:
            first.doubt +
            next.doubt +
            (joined ? _Doubt.none : const _Doubt(20, uncertain: true)),
      );
      yield* _withEach(both);
      yield* _withMore(both);
    }
  }

  Iterable<_Subject> _withEach(_Subject subject) sync* {
    yield subject;
    for (final phrase in _each) {
      if (!_startsWith(tokens, subject.end, phrase)) continue;
      yield _Subject(
        subject.who,
        subject.end + phrase.length,
        players: subject.players,
        doubt: subject.doubt,
      );
    }
  }

  Iterable<_Subject> _oneFrom(int start) sync* {
    if (start >= tokens.length) return;
    final token = tokens[start];
    if (_pronouns.contains(token.key) && !_isName(token)) {
      yield _Subject(
        _Who.players,
        start + 1,
        players: [me ?? _unknownMe],
        // "Mình" cũng có thể là Minh.
        doubt: _Doubt(
          names.any((n) => n.stripped == token.stripped) ? 10 : 0,
          usesMe: true,
        ),
      );
    }
    for (
      var end = start + 1;
      end <= start + maxNameTokens && end <= tokens.length;
      end++
    ) {
      final heard = _heard(start, end);
      for (final match in _matchNames(start, end)) {
        yield _Subject(
          _Who.players,
          end,
          players: [match.player],
          doubt: _Doubt(
            match.cost,
            uncertain: match.uncertain,
            guesses: match.guessed ? {heard: match.player} : const {},
            learned: match.learned ? {heard: match.player} : const {},
          ),
        );
      }
    }
  }

  /// [start] và mọi vị trí tới được bằng cách bỏ qua các từ trong [fillers].
  Iterable<int> _skip(int start, Set<String> fillers) sync* {
    yield start;
    for (var i = start; i < tokens.length; i++) {
      if (!fillers.contains(tokens[i].key) || _isName(tokens[i])) return;
      yield i + 1;
    }
  }

  bool _isName(Token token) => names.any((n) => n.key == token.key);

  bool _isNumber(Token token) => parseNumber([token]) != null;

  /// Từ không mang nghĩa gì trong một lệnh.
  bool _isStray(Token token) =>
      !_isName(token) &&
      !_pronouns.contains(token.key) &&
      !_negations.contains(token.key) &&
      !_isNumber(token);

  /// Từ có nghĩa riêng thì không thể là một cái tên bị nghe nhầm.
  bool _mayBeMisheardName(Token token) =>
      _isStray(token) && !{'cong', 'tru', 'diem'}.contains(token.stripped);

  bool _crossesBreak(int start, int end) =>
      tokens.sublist(start + 1, end).any((t) => t.afterBreak);

  String _heard(int start, int end) =>
      tokens.sublist(start, end).map((t) => t.key).join(' ');

  List<_NameMatch> _matchNames(int start, int end) =>
      _names[(start, end)] ??= _findNames(start, end);

  List<_NameMatch> _findNames(int start, int end) {
    if (_crossesBreak(start, end)) return const [];
    final span = tokens.sublist(start, end);
    final key = _heard(start, end);
    final text = span.map((t) => t.text).join(' ');
    final stripped = span.map((t) => t.stripped).join(' ');
    final mayBeMisheard = span.every(_mayBeMisheardName);
    final confirmed = nicknames[key] ?? const {};

    final matches = <_NameMatch>[];
    for (final name in names) {
      final times = confirmed[name.player.id] ?? 0;
      if (name.key == key) {
        matches.add(_NameMatch(name.player, 0));
      } else if (name.stripped == stripped) {
        matches.add(_NameMatch(name.player, 10));
      } else if (name.hasManyWords && name.key.split(' ').last == key) {
        matches.add(_NameMatch(name.player, 5));
      } else if (name.hasManyWords &&
          name.stripped.split(' ').last == stripped) {
        matches.add(_NameMatch(name.player, 15));
      } else if (times >= trustedAfter && confirmed.length == 1) {
        matches.add(_NameMatch(name.player, 20, learned: true));
      } else if (times > 0) {
        matches.add(
          _NameMatch(
            name.player,
            45 - 5 * times.clamp(0, trustedAfter),
            uncertain: true,
            guessed: true,
          ),
        );
      } else if (mayBeMisheard) {
        final distance = _distance(name, text, stripped);
        if (distance != null) {
          matches.add(
            _NameMatch(
              name.player,
              _guessCost + 10 * distance,
              uncertain: true,
              guessed: true,
            ),
          );
        }
      }
    }
    return matches;
  }

  /// So theo âm; tên không phải tiếng Việt thì so theo mặt chữ.
  int? _distance(_PlayerName name, String text, String stripped) {
    if ('${name.player.name} $text'.split(' ').every(isSyllable)) {
      return soundDistance(name.player.name, text);
    }
    final length = name.stripped.length;
    final allowed = length <= 3 ? 0 : (length <= 5 ? 1 : 2);
    final byLetter = editDistance(name.stripped, stripped);
    return byLetter <= allowed ? byLetter + 1 : null;
  }

  ({int sign, int cost, bool loose, bool uncertain})? _operatorAt(int index) {
    if (index >= tokens.length) return null;
    final token = tokens[index];
    return switch (token.text) {
      '+' || 'cộng' => _op(1, 0),
      '-' || 'trừ' => _op(-1, 0),
      _ when token.stripped == 'cong' => _op(1, 10),
      _ when token.stripped == 'tru' => _op(-1, 10),
      _ when _loosePlus.contains(token.key) => _op(1, 5, loose: true),
      _ when _looseMinus.contains(token.key) => _op(-1, 5, loose: true),
      'an' => _op(1, 35, uncertain: true),
      _ when _plusMisheard.contains(token.stripped) => _op(1, 30),
      _ when _minusMisheard.contains(token.stripped) => _op(-1, 30),
      // "Hùng thứ hai" cũng có thể là về nhì.
      'thứ' => _op(-1, 35, uncertain: true),
      _ => null,
    };
  }

  /// Động từ đứng trước tên: ngoài cộng, trừ còn có ghi, cho, phạt.
  ({int sign, int cost, bool loose, bool uncertain})? _leadingOperatorAt(
    int index,
  ) {
    final token = tokens[index];
    if (_isName(token)) return null;
    if (_leadingPlus.contains(token.key)) return _op(1, 5, loose: true);
    if (_leadingMinus.contains(token.key)) return _op(-1, 5, loose: true);
    if (const {'cong', 'tru', '+', '-'}.contains(token.stripped)) {
      return _operatorAt(index);
    }
    return null;
  }

  static ({int sign, int cost, bool loose, bool uncertain}) _op(
    int sign,
    int cost, {
    bool loose = false,
    bool uncertain = false,
  }) => (sign: sign, cost: cost, loose: loose, uncertain: uncertain);

  Iterable<(int, NumberMatch)> _numbersFrom(int start) sync* {
    for (
      var end = start + 1;
      end <= tokens.length && end <= start + maxNumberTokens;
      end++
    ) {
      if (_crossesBreak(start, end)) return;
      final number = parseNumber(tokens.sublist(start, end), isName: _isName);
      if (number != null) yield (end, number);
    }
  }

  /// Tìm chỗ hỏng đầu tiên để hỏi lại đúng phần chưa rõ.
  String _explain() {
    final operators = [
      for (var i = 0; i < tokens.length; i++)
        if (_operatorAt(i) case final op? when op.cost < 30 && !op.loose) i,
    ];
    if (operators.isEmpty) {
      final heard = tokens.take(_maxQuotedWords).map((t) => t.text).join(' ');
      final more = tokens.length > _maxQuotedWords ? '…' : '';
      return 'Chưa hiểu "$heard$more".';
    }

    var start = 0;
    for (final at in operators) {
      Player? player;
      for (var nameStart = start; nameStart < at; nameStart++) {
        final matches = _matchNames(nameStart, at);
        if (matches.isNotEmpty) {
          player = matches.first.player;
          break;
        }
      }
      if (player == null) {
        var from = start;
        for (final next in _skip(start, _beforeName)) {
          if (next < at) from = next;
        }
        final heard = tokens.sublist(from, at).map((t) => t.text).join(' ');
        return heard.isEmpty
            ? 'Chưa nghe rõ tên người chơi.'
            : 'Không có người chơi nào tên "$heard".';
      }
      final numbers = [
        for (final from in _skip(at + 1, _beforeNumber)) ..._numbersFrom(from),
      ];
      if (numbers.isEmpty) {
        final verb = _operatorAt(at)!.sign > 0 ? 'cộng' : 'trừ';
        return '${player.name} $verb mấy?';
      }
      start = _skip(numbers.last.$1, _afterNumber).last;
    }
    return 'Chưa nghe rõ cả câu, nói lại giúp nhé.';
  }
}
