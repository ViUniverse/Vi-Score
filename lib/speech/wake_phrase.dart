import '../command/vietnamese_text.dart';
import 'voice_ports.dart';

const wakePhrase = 'Bảng điểm ơi';

final _target = stripMarks(wakePhrase);
final _wordCount = _target.split(' ').length;

/// Chữ "ơi" nghe rõ.
const _callWords = {'oi', 'ui'};
const _maxDistance = 2;

/// Chữ "ơi" dính vào từ sau nên bị chép sai, ví dụ "bảng điểm ở".
const _blurredCallWords = {'o', 'boi', 'doi', 'hoi', 'loi', 'toi'};
const _maxBlurredDistance = 3;

class WakeMatch {
  const WakeMatch({
    required this.start,
    required this.command,
    required this.certain,
  });

  /// Vị trí mẫu âm thanh nơi lời gọi bắt đầu.
  final int start;

  /// Phần câu sau lời gọi, có thể rỗng.
  final String command;

  /// Nếu false thì chỉ được tin khi [command] là một lệnh hợp lệ, vì có thể
  /// là câu thường như "bảng điểm ở đâu".
  final bool certain;
}

/// Tìm lời gọi cuối cùng trong câu. Trước nó có thể là tiếng nói chuyện dính
/// liền. Luôn đòi chữ "ơi" hoặc âm gần nó, để
/// "bảng điểm đâu rồi" không đánh thức app.
WakeMatch? findWakePhrase(Transcript transcript) {
  final words = transcript.words;
  for (var i = words.length - _wordCount; i >= 0; i--) {
    final end = i + _wordCount;
    final heard = [for (final w in words.sublist(i, end)) stripMarks(w.text)];
    final distance = editDistance(heard.join(' '), _target);
    final certain = _callWords.contains(heard.last) && distance <= _maxDistance;
    if (certain ||
        _blurredCallWords.contains(heard.last) &&
            distance <= _maxBlurredDistance) {
      return WakeMatch(
        start: words[i].start,
        command: words.skip(end).map((w) => w.text).join(' '),
        certain: certain,
      );
    }
  }
  return null;
}
