import 'vietnamese_text.dart';

/// Số dài nhất cần nhiều từ nhất:
/// "chín trăm chín mươi chín nghìn chín trăm chín mươi chín".
const maxNumberTokens = 11;

class NumberMatch {
  const NumberMatch(this.value, {required this.cost, required this.uncertain});

  final int value;

  /// 0 nếu đúng hoàn toàn; tăng theo số từ bị sai dấu hoặc nghe nhầm.
  final int cost;

  /// Có từ phải đoán theo lỗi nghe nhầm, nên hỏi lại trước khi ghi.
  final bool uncertain;
}

enum _Kind { unit, ten, dozen, hundred, thousand, zeroLink, half }

class _Word {
  const _Word(this.kind, [this.value = 0, this.unitForm = false]);

  final _Kind kind;
  final int value;

  /// "mốt", "tư", "lăm": chỉ đứng sau hàng chục, nên "hai mốt" là 21.
  final bool unitForm;
}

const _words = <String, _Word>{
  'không': _Word(_Kind.unit, 0),
  'một': _Word(_Kind.unit, 1),
  'mốt': _Word(_Kind.unit, 1, true),
  'hai': _Word(_Kind.unit, 2),
  'ba': _Word(_Kind.unit, 3),
  'bốn': _Word(_Kind.unit, 4),
  'tư': _Word(_Kind.unit, 4, true),
  'năm': _Word(_Kind.unit, 5),
  'lăm': _Word(_Kind.unit, 5, true),
  'nhăm': _Word(_Kind.unit, 5, true),
  'sáu': _Word(_Kind.unit, 6),
  'bảy': _Word(_Kind.unit, 7),
  'bẩy': _Word(_Kind.unit, 7),
  'tám': _Word(_Kind.unit, 8),
  'chín': _Word(_Kind.unit, 9),
  'mười': _Word(_Kind.ten),
  'mươi': _Word(_Kind.ten),
  'chục': _Word(_Kind.dozen),
  'trăm': _Word(_Kind.hundred),
  'nghìn': _Word(_Kind.thousand),
  'ngàn': _Word(_Kind.thousand),
  'linh': _Word(_Kind.zeroLink),
  'lẻ': _Word(_Kind.zeroLink),
  'rưỡi': _Word(_Kind.half),
};

/// Các từ model hay nghe nhầm, theo kết quả test.
const _misheard = <String, _Word>{
  'nguoi': _Word(_Kind.ten),
  'moi': _Word(_Kind.unit, 1),
  'bai': _Word(_Kind.unit, 7),
};

final _byKey = {for (final e in _words.entries) toneKey(e.key): e.value};
final _byStripped = () {
  final result = <String, _Word>{};
  for (final e in _words.entries) {
    // "một" đứng trước "mốt" nên bản bỏ dấu "mot" được hiểu là "một".
    result.putIfAbsent(stripMarks(e.key), () => e.value);
  }
  return result;
}();

/// Đọc toàn bộ [tokens] thành một số dương, hoặc null nếu không phải số.
/// [isName] cho biết một từ có trùng đúng tên người chơi hay không.
NumberMatch? parseNumber(List<Token> tokens, {bool Function(Token)? isName}) {
  if (tokens.isEmpty || tokens.length > maxNumberTokens) return null;

  if (tokens.length == 1) {
    final digits = tokens.first.text.replaceAll('.', '');
    if (RegExp(r'^\d{1,6}$').hasMatch(digits) &&
        (!tokens.first.text.contains('.') ||
            RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(tokens.first.text))) {
      final value = int.parse(digits);
      return value == 0 ? null : NumberMatch(value, cost: 0, uncertain: false);
    }
  }

  final words = <_Word>[];
  var cost = 0;
  var uncertain = false;
  for (final token in tokens) {
    final digit = RegExp(r'^\d$').hasMatch(token.text)
        ? _Word(_Kind.unit, int.parse(token.text))
        : null;
    final exact = digit ?? _byKey[token.key];
    final toneless = _byStripped[token.stripped];
    final misheard = _misheard[token.stripped];
    if (exact != null) {
      words.add(exact);
    } else if (toneless != null) {
      words.add(toneless);
      cost += 10;
      // "Linh cộng mười Nam" có thể là 15, cũng có thể là câu bị cắt ngang.
      uncertain = uncertain || (isName?.call(token) ?? false);
    } else if (misheard != null) {
      words.add(misheard);
      cost += 30;
      uncertain = true;
    } else {
      return null;
    }
  }
  final value = _evaluate(words);
  if (value == null || value == 0) return null;
  return NumberMatch(value, cost: cost, uncertain: uncertain);
}

int? _evaluate(List<_Word> words) {
  final split = words.indexWhere((w) => w.kind == _Kind.thousand);
  if (split == -1) return _belowThousand(words);

  final head = split == 0 ? 1 : _belowThousand(words.sublist(0, split));
  if (head == null || head == 0) return null;
  final rest = words.sublist(split + 1);
  final tail = switch (rest) {
    [] => 0,
    [_Word(kind: _Kind.half)] => 500,
    // "một nghìn hai" là 1200.
    [_Word(kind: _Kind.unit, value: > 0 && final value)] => value * 100,
    [_Word(kind: _Kind.zeroLink), _Word(kind: _Kind.unit, :final value)] =>
      value,
    _ => _belowThousand(rest, afterThousand: true),
  };
  return tail == null ? null : head * 1000 + tail;
}

int? _belowThousand(List<_Word> words, {bool afterThousand = false}) {
  final split = words.indexWhere((w) => w.kind == _Kind.hundred);
  if (split == -1) return _belowHundred(words);

  final int hundreds;
  if (split == 0) {
    hundreds = 1;
  } else if (split == 1 && words.first.kind == _Kind.unit) {
    hundreds = words.first.value;
  } else {
    return null;
  }
  if (hundreds == 0 && !afterThousand) return null;

  final rest = words.sublist(split + 1);
  final tail = switch (rest) {
    [] => 0,
    [_Word(kind: _Kind.half)] => 50,
    // "một trăm hai" là 120; 102 phải nói "một trăm linh hai".
    [_Word(kind: _Kind.unit, value: > 0 && final value)] => value * 10,
    [_Word(kind: _Kind.zeroLink), _Word(kind: _Kind.unit, :final value)] =>
      value,
    _ => _belowHundred(rest),
  };
  return tail == null ? null : hundreds * 100 + tail;
}

int? _belowHundred(List<_Word> words) => switch (words) {
  [_Word(kind: _Kind.unit, :final value)] => value,
  [_Word(kind: _Kind.ten || _Kind.dozen)] => 10,
  [
    _Word(kind: _Kind.ten),
    _Word(kind: _Kind.unit, value: > 0 && final value),
  ] =>
    10 + value,
  [
    _Word(kind: _Kind.unit, value: > 1 && final value),
    _Word(kind: _Kind.ten || _Kind.dozen),
  ] =>
    value * 10,
  [
    _Word(kind: _Kind.unit, value: > 1 && final tens),
    _Word(kind: _Kind.ten),
    _Word(kind: _Kind.unit, value: > 0 && final units),
  ] =>
    tens * 10 + units,
  // Nói tắt: "hai mốt", "ba lăm", "hai tư".
  [
    _Word(kind: _Kind.unit, value: > 1 && final tens, unitForm: false),
    _Word(kind: _Kind.unit, value: final units, unitForm: true),
  ] =>
    tens * 10 + units,
  _ => null,
};
