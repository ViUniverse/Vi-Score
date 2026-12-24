import '../domain/models.dart';
import 'vietnamese_number.dart';
import 'vietnamese_text.dart';

sealed class Command {
  const Command();
}

class ScoreCommand extends Command {
  const ScoreCommand(this.changes, {this.needsConfirmation = false});

  final List<ScoreChange> changes;

  /// Đã phải đoán tên hoặc số, nên hỏi lại trước khi ghi.
  final bool needsConfirmation;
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

/// Trả lời câu app vừa hỏi lại.
class AnswerCommand extends Command {
  const AnswerCommand({required this.accept});

  final bool accept;
}

/// Không hiểu chắc chắn. Không được ghi gì, kể cả phần nghe rõ trong câu,
/// để người chơi nói lại cả câu mà không bị ghi hai lần.
class UnclearCommand extends Command {
  const UnclearCommand(this.message);

  final String message;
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
};

Set<String> _keys(String words) => words.split(' ').map(toneKey).toSet();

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

const _plusMisheard = {'tong', 'cung'};
const _minusMisheard = {'chu', 'chua', 'tro'};

/// Hai cách hiểu có chi phí chênh nhau ít hơn mức này thì coi là mơ hồ.
const _ambiguityMargin = 5;
const _maxTokens = 80;
const _maxQuotedWords = 8;
const _maxAlternatives = 6;

bool _isHesitation(List<Token> tokens) =>
    tokens.every((t) => _hesitations.contains(t.key));

/// Câu rỗng hoặc chỉ có tiếng ừ, à.
bool isHesitation(String text) => _isHesitation(tokenize(text));

/// Hiểu một câu lệnh tiếng Việt với danh sách người chơi cho trước.
///
/// Câu được chia thành chuỗi [tên][cộng|trừ][số] phủ kín mọi từ, rồi chọn cách
/// chia ít phải đoán nhất. Nhờ vậy "năm" cuối một số không nuốt mất người chơi
/// tên Nam ở lệnh kế tiếp.
Command parseCommand(String text, List<Player> players) {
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

  return _ScoreParser(tokens, players).parse();
}

class _NameMatch {
  const _NameMatch(this.player, this.cost, {this.uncertain = false});

  final Player player;
  final int cost;
  final bool uncertain;
}

class _Reading {
  const _Reading(this.changes, this.cost, this.uncertain);

  static const end = _Reading([], 0, false);

  final List<ScoreChange> changes;
  final int cost;
  final bool uncertain;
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
  _ScoreParser(this.tokens, List<Player> players)
    : names = players.map(_PlayerName.new).toList() {
    maxNameTokens = names.fold(
      1,
      (max, n) => n.wordCount > max ? n.wordCount : max,
    );
  }

  final List<Token> tokens;
  final List<_PlayerName> names;
  late final int maxNameTokens;
  final _memo = <int, List<_Reading>>{};

  Command parse() {
    final readings = _readFrom(0);
    if (readings.isEmpty) return UnclearCommand(_explain());

    final best = readings.first;
    if (readings.length > 1 &&
        readings[1].cost - best.cost < _ambiguityMargin) {
      return UnclearCommand(
        'Chưa rõ: ${best.changes.join(', ')} hay '
        '${readings[1].changes.join(', ')}?',
      );
    }
    return ScoreCommand(best.changes, needsConfirmation: best.uncertain);
  }

  /// Các cách hiểu từ vị trí [start] đến hết câu, tốt nhất đứng đầu.
  List<_Reading> _readFrom(int start) {
    if (start == tokens.length) return const [_Reading.end];
    final cached = _memo[start];
    if (cached != null) return cached;

    final found = <String, _Reading>{};
    for (final nameStart in _skip(start, _beforeName)) {
      for (
        var nameEnd = nameStart + 1;
        nameEnd <= nameStart + maxNameTokens && nameEnd < tokens.length;
        nameEnd++
      ) {
        final nameMatches = _matchNames(nameStart, nameEnd);
        if (nameMatches.isEmpty) continue;
        for (final opAt in _skip(nameEnd, _beforeOperator)) {
          final op = _operatorAt(opAt);
          if (op == null) continue;
          for (final numberStart in _skip(opAt + 1, _beforeNumber)) {
            for (final (numberEnd, number) in _numbersFrom(numberStart)) {
              for (final next in _skip(numberEnd, _afterNumber)) {
                final skipped =
                    (nameStart - start) +
                    (opAt - nameEnd) +
                    (numberStart - opAt - 1) +
                    (next - numberEnd);
                for (final rest in _readFrom(next)) {
                  for (final name in nameMatches) {
                    final reading = _Reading(
                      [
                        ScoreChange(name.player, op.sign * number.value),
                        ...rest.changes,
                      ],
                      name.cost + op.cost + number.cost + skipped + rest.cost,
                      name.uncertain || number.uncertain || rest.uncertain,
                    );
                    final id = reading.changes
                        .map((c) => '${c.player.id}:${c.delta}')
                        .join('|');
                    final previous = found[id];
                    if (previous == null || reading.cost < previous.cost) {
                      found[id] = reading;
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
    final sorted = found.values.toList()
      ..sort((a, b) => a.cost.compareTo(b.cost));
    return _memo[start] = sorted.take(_maxAlternatives).toList();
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

  bool _crossesBreak(int start, int end) =>
      tokens.sublist(start + 1, end).any((t) => t.afterBreak);

  List<_NameMatch> _matchNames(int start, int end) {
    if (_crossesBreak(start, end)) return const [];
    final span = tokens.sublist(start, end);
    final key = span.map((t) => t.key).join(' ');
    final stripped = span.map((t) => t.stripped).join(' ');

    final matches = <_NameMatch>[];
    for (final name in names) {
      if (name.key == key) {
        matches.add(_NameMatch(name.player, 0));
      } else if (name.stripped == stripped) {
        matches.add(_NameMatch(name.player, 10));
      } else if (name.hasManyWords && name.key.split(' ').last == key) {
        matches.add(_NameMatch(name.player, 5));
      } else if (name.hasManyWords &&
          name.stripped.split(' ').last == stripped) {
        matches.add(_NameMatch(name.player, 15));
      } else {
        final distance = editDistance(name.stripped, stripped);
        final length = name.stripped.length;
        final allowed = length <= 2 ? 0 : (length <= 5 ? 1 : 2);
        if (distance <= allowed) {
          matches.add(
            _NameMatch(name.player, 50 + 10 * distance, uncertain: true),
          );
        }
      }
    }
    return matches;
  }

  ({int sign, int cost})? _operatorAt(int index) {
    if (index >= tokens.length) return null;
    final token = tokens[index];
    return switch (token.text) {
      '+' || 'cộng' => (sign: 1, cost: 0),
      '-' || 'trừ' => (sign: -1, cost: 0),
      _ when token.stripped == 'cong' => (sign: 1, cost: 10),
      _ when token.stripped == 'tru' => (sign: -1, cost: 10),
      _ when _plusMisheard.contains(token.stripped) => (sign: 1, cost: 30),
      _ when _minusMisheard.contains(token.stripped) => (sign: -1, cost: 30),
      _ => null,
    };
  }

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
        if (_operatorAt(i) case final op? when op.cost < 30) i,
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
