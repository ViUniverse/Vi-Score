import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'vietnamese_text.dart';

/// Hai từ cách nhau quá mức này thì không coi là nghe nhầm của nhau.
const maxSoundDistance = 3;

class _Syllable {
  const _Syllable(this.onset, this.vowel, this.coda, this.tone);

  final String onset;
  final String vowel;
  final String coda;
  final String tone;
}

final _tones = RegExp('[\u0300\u0301\u0303\u0309\u0323]');
final _parts = RegExp(
  r'^(ngh|ng|nh|gh|gi(?=[aăâeêoôơuư])|kh|ph|th|tr|ch|qu|[bcdđghklmnpqrstvx])?'
  r'([aăâeêioôơuưy]+?)(ch|nh|ng|[cmnpt]|(?<=.)[iyou])?$',
);

const _sameOnset = {
  'k': 'c',
  'gh': 'g',
  'ngh': 'ng',
  'gi': 'd',
  'r': 'd',
  'v': 'd',
  'x': 's',
  'ch': 'tr',
};
const _nearOnsets = [
  {'', 'h', 'kh', 'c', 'g'},
  {'l', 'n', 'd'},
  {'m', 'n', 'nh', 'ng'},
  {'t', 'th', 'đ', 'tr'},
  {'b', 'p', 'ph'},
];
const _nearVowels = [
  {'a', 'ă', 'â'},
  {'i', 'iê', 'ia', 'ê'},
  {'u', 'uô', 'ua', 'ô'},
  {'ư', 'ươ', 'ưa', 'ơ'},
  {'uâ', 'uô', 'uê', 'â'},
  {'o', 'oa', 'ô'},
  {'e', 'ê', 'oe'},
];
const _nasals = {'m', 'n', 'nh', 'ng'};
const _stops = {'c', 'ch', 'p', 't'};
const _glides = {'i', 'o', 'u'};

/// Từ này có thể là một âm tiết tiếng Việt.
bool isSyllable(String word) => _split(word) != null;

_Syllable? _split(String word) {
  // Model chép tên đọc một âm như "Vy" thành một chữ cái.
  if (RegExp(r'^[bcdđghklmnpqrstvx]$').hasMatch(word)) word = '${word}i';
  final decomposed = unorm.nfd(normalize(word));
  final tone = _tones.firstMatch(decomposed)?[0] ?? '';
  final match = _parts.firstMatch(unorm.nfc(decomposed.replaceAll(_tones, '')));
  if (match == null) return null;
  final onset = match[1] ?? '';
  final coda = match[3] ?? '';
  return _Syllable(
    _sameOnset[onset] ?? onset,
    match[2]!.replaceAll('y', 'i'),
    coda == 'y' ? 'i' : coda,
    // Hỏi và ngã đọc gần như nhau ở nhiều vùng.
    tone == '\u0303' ? '\u0309' : tone,
  );
}

bool _near(List<Set<String>> groups, String a, String b) =>
    groups.any((g) => g.contains(a) && g.contains(b));

int _codaDistance(String a, String b) {
  if (a == b) return 0;
  if (_nasals.contains(a) && _nasals.contains(b)) return 1;
  if (_stops.contains(a) && _stops.contains(b)) return 1;
  // Model hay làm rơi âm cuối: "Linh" thành "li".
  if (a.isEmpty || b.isEmpty) {
    return _glides.contains(a) || _glides.contains(b) ? 2 : 1;
  }
  return 3;
}

int? _wordDistance(String a, String b) {
  final x = _split(a), y = _split(b);
  if (x == null || y == null) return null;
  if (x.vowel != y.vowel && !_near(_nearVowels, x.vowel, y.vowel)) return null;
  final onset = x.onset == y.onset
      ? 0
      : _near(_nearOnsets, x.onset, y.onset)
      ? 1
      : 2;
  return onset +
      (x.vowel == y.vowel ? 0 : 1) +
      _codaDistance(x.coda, y.coda) +
      (x.tone == y.tone ? 0 : 1);
}

/// Độ lệch về âm đầu, vần và thanh giữa hai tên, 0 là đọc giống hệt nhau.
/// Null nếu nghe khác hẳn, hoặc có từ không phải âm tiết tiếng Việt.
int? soundDistance(String a, String b) {
  final x = a.split(' '), y = b.split(' ');
  if (x.length != y.length) return null;
  var total = 0;
  for (var i = 0; i < x.length; i++) {
    final distance = _wordDistance(x[i], y[i]);
    if (distance == null) return null;
    total += distance;
  }
  return total <= maxSoundDistance ? total : null;
}
