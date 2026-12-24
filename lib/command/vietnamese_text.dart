import 'package:unorm_dart/unorm_dart.dart' as unorm;

final _toneMarks = RegExp('[\u0300\u0301\u0303\u0309\u0323]');
final _allMarks = RegExp('[\u0300-\u036f]');

/// Chữ thường, dạng NFC, gộp khoảng trắng.
String normalize(String text) =>
    unorm.nfc(text.toLowerCase()).trim().replaceAll(RegExp(r'\s+'), ' ');

/// Bỏ hết dấu: "Hùng" -> "hung", "Đạt" -> "dat".
String stripMarks(String text) => unorm
    .nfd(text.toLowerCase())
    .replaceAll(_allMarks, '')
    .replaceAll('đ', 'd');

/// Khoá so sánh giữ nguyên dấu nhưng không phụ thuộc vị trí đặt dấu thanh,
/// để "hoà" và "hòa" được coi là một.
String toneKey(String text) => normalize(text)
    .split(' ')
    .map((word) {
      final decomposed = unorm.nfd(word);
      final tones = _toneMarks.allMatches(decomposed).map((m) => m[0]).join();
      return decomposed.replaceAll(_toneMarks, '') + tones;
    })
    .join(' ');

/// Khoảng cách Levenshtein.
int editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final gap =
          1 + (previous[j] < current[j - 1] ? previous[j] : current[j - 1]);
      current[j] = substitution < gap ? substitution : gap;
    }
    previous = current;
  }
  return previous[b.length];
}

class Token {
  Token(this.text, {required this.afterBreak})
    : key = toneKey(text),
      stripped = stripMarks(text);

  final String text;
  final String key;
  final String stripped;

  /// Có dấu câu ngay trước từ này. Tên và số không được vắt qua dấu câu.
  final bool afterBreak;
}

final _tokenPattern = RegExp(
  // Số có phân cách nghìn (1.000), số thường, dấu + -, từ, dấu câu.
  r'\d{1,3}(?:\.\d{3})+(?![\d.,]*\d)|\d+(?:[.,]\d+)*|[+\-−–]|[\p{L}\p{M}]+|[^\s]',
  unicode: true,
);
final _wordPattern = RegExp(r'^[\d\p{L}\p{M}+\-]', unicode: true);

List<Token> tokenize(String text) {
  final tokens = <Token>[];
  var afterBreak = false;
  for (final match in _tokenPattern.allMatches(normalize(text))) {
    final raw = match[0]!.replaceAll(RegExp('[−–]'), '-');
    if (_wordPattern.hasMatch(raw)) {
      tokens.add(Token(raw, afterBreak: afterBreak));
      afterBreak = false;
    } else {
      afterBreak = true;
    }
  }
  return tokens;
}
