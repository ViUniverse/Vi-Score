import '../command/command_parser.dart';
import '../command/vietnamese_text.dart';
import 'voice_ports.dart';

const wakePhrase = 'Ghi điểm';

/// Chữ "ghi" bị chép sai khi dính vào từ trước, ví dụ "đánh dv điểm".
const _blurredFirst = {'gi', 'di', 'dv', 'iv', 'khi'};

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
  /// là câu thường như "ai ghi điểm đấy".
  final bool certain;
}

/// Tìm lời gọi cuối cùng trong câu. Trước nó có thể là tiếng nói chuyện dính
/// liền.
///
/// "Ghi điểm" cũng hay gặp trong lúc nói chuyện, nên chỉ chắc chắn là gọi app
/// khi nó mở đầu câu.
WakeMatch? findWakePhrase(Transcript transcript) {
  final words = transcript.words;
  for (var i = words.length - 2; i >= 0; i--) {
    if (stripMarks(words[i + 1].text) != 'diem') continue;
    final first = stripMarks(words[i].text);
    final clear = first == 'ghi';
    if (!clear && !_blurredFirst.contains(first)) continue;
    final before = words.take(i).map((w) => w.text).join(' ');
    return WakeMatch(
      start: words[i].start,
      command: words.skip(i + 2).map((w) => w.text).join(' '),
      certain: clear && isHesitation(before),
    );
  }
  return null;
}
