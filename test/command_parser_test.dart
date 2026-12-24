import 'package:flutter_test/flutter_test.dart';
import 'package:vi_score/command/command_parser.dart';
import 'package:vi_score/command/vietnamese_number.dart';
import 'package:vi_score/command/vietnamese_text.dart';
import 'package:vi_score/domain/models.dart';

const _default = ['Linh', 'Nam', 'Hùng', 'Trang', 'Tuấn', 'Mai'];

/// Kết quả ở dạng chữ: "Linh +5, Nam -2", thêm "?" nếu cần xác nhận.
String run(
  String text, [
  List<String> names = _default,
  Player? me,
  bool ownVoice = true,
]) {
  final players = [for (final n in names) Player(id: n, name: n)];
  return switch (parseCommand(text, players, me: me, ownVoice: ownVoice)) {
    ScoreCommand(
      :final changes,
      :final needsConfirmation,
      :final replacesLast,
    ) =>
      (replacesLast ? 'sửa ' : '') +
          changes.join(', ') +
          (needsConfirmation ? '?' : ''),
    WhoAmICommand() => 'who',
    UndoCommand() => 'undo',
    ReadTotalsCommand() => 'totals',
    NewGameCommand() => 'new',
    AnswerCommand(:final accept) => accept ? 'yes' : 'no',
    UnclearCommand(:final message) => 'unclear: $message',
  };
}

void main() {
  void check(Map<String, String> cases, [List<String> names = _default]) {
    cases.forEach((text, expected) {
      test('"$text" $names', () => expect(run(text, names), expected));
    });
  }

  group('15 câu trong bộ test giọng nói', () {
    check({
      'Linh cộng năm': 'Linh +5',
      'Nam trừ hai': 'Nam -2',
      'Hùng cộng mười': 'Hùng +10',
      'Trang trừ ba': 'Trang -3',
      'Tuấn cộng mười lăm': 'Tuấn +15',
      'Mai cộng hai mươi': 'Mai +20',
      'Linh trừ bảy': 'Linh -7',
      'Nam cộng một': 'Nam +1',
      'Hùng trừ bốn': 'Hùng -4',
      'Trang cộng hai mươi mốt': 'Trang +21',
      'Tuấn trừ sáu': 'Tuấn -6',
      'Mai cộng tám': 'Mai +8',
      'Linh cộng ba mươi': 'Linh +30',
      'Nam trừ chín': 'Nam -9',
      'Hùng cộng mười hai': 'Hùng +12',
    });
  });

  group('lỗi của script cũ', () {
    check({
      'Linh cộng mười, Nam trừ hai': 'Linh +10, Nam -2',
      'Khoa cộng năm': 'unclear: Không có người chơi nào tên "khoa".',
      'Linh cộng một trăm': 'Linh +100',
      'hoàn tác': 'undo',
      'Hoàn tác.': 'undo',
      'tổng điểm': 'totals',
      'ván mới': 'new',
    });
  });

  group('nhiều lệnh một câu', () {
    check({
      'linh cộng mười nam trừ hai': 'Linh +10, Nam -2',
      'linh cộng mười năm trừ hai': 'Linh +10, Nam -2',
      'linh cộng mười lăm nam trừ hai': 'Linh +15, Nam -2',
      'linh cộng năm nam trừ hai hùng cộng ba': 'Linh +5, Nam -2, Hùng +3',
      'nam cộng một trăm linh trừ năm': 'Nam +100, Linh -5',
      'nam cộng một trăm linh năm': 'Nam +105',
      'Linh cộng năm và Linh cộng năm': 'Linh +5, Linh +5',
    });
  });

  group('không ghi khi một phần câu chưa rõ', () {
    check({
      'Linh cộng mười, Khoa trừ hai':
          'unclear: Không có người chơi nào tên "khoa".',
      'Linh cộng': 'unclear: Linh cộng mấy?',
      'Nam trừ xyz': 'unclear: Nam trừ mấy?',
      'cộng năm': 'unclear: Chưa nghe rõ tên người chơi.',
      'ê mày đánh lá đó làm gì vậy trời':
          'unclear: Chưa hiểu "ê mày đánh lá đó làm gì vậy…".',
      '': 'unclear: Chưa nghe thấy gì.',
      'ừ': 'unclear: Chưa nghe thấy gì.',
    });
    for (final text in [
      'Linh cộng năm trừ hai',
      'Linh không cộng năm',
      'Linh cộng hai năm',
      'Linh cộng không',
      'Linh cộng 2,5',
      'Lan Anh cộng năm',
      'Linh cộng mười, Nam',
      'Linh cộng năm hoàn tác',
    ]) {
      test(text, () => expect(run(text), startsWith('unclear')));
    }
  });

  group('nghe nhầm', () {
    check({
      'linh cong nam muoi': 'Linh +50?',
      'hung tru bay': 'Hùng -7',
      'Linh tổng năm': 'Linh +5',
      'Hùng chưa ba': 'Hùng -3',
      'Lin cộng năm': 'Linh +5?',
      'Tran cộng năm': 'Trang +5?',
      'Linh cộng người': 'Linh +10?',
      'Linh cộng mười nam': 'Linh +15?',
      'ừ Linh được cộng thêm năm điểm nhé': 'Linh +5',
      'Linh +5, Nam -2': 'Linh +5, Nam -2',
      'Linh cộng 1.000': 'Linh +1000',
      'việt nam cộng một': 'Nam +1',
      'linh trừ bài': 'Linh -7?',
      'hồng cộng mười': 'Hùng +10?',
      'Đúng rồi': 'yes',
      'đừng': 'no',
      'không phải': 'no',
    });
  });

  group('tên khó', () {
    check(
      {'Hưng cộng hai': 'Hưng +2', 'Hùng cộng hai': 'Hùng +2'},
      ['Hưng', 'Hùng'],
    );
    check(
      {'hung cộng hai': 'unclear: Chưa rõ: Hưng +2 hay Hùng +2?'},
      ['Hưng', 'Hùng'],
    );
    check(
      {
        'Công cộng năm': 'Công +5',
        'Linh cộng hai mươi Ba trừ năm': 'Linh +20, Ba -5',
        'Linh cộng năm Trâm trừ hai': 'Linh +5, Trâm -2',
        'Trâm cộng một trăm': 'Trâm +100',
        'hoà cộng một': 'Hòa +1',
      },
      ['Công', 'Linh', 'Ba', 'Trâm', 'Hòa', 'Hoa'],
    );
    check(
      {
        'Lan Anh trừ ba': 'Lan Anh -3',
        'Tuấn Anh cộng ba': 'Tuấn Anh +3',
        'Anh cộng ba': 'unclear: Chưa rõ: Lan Anh +3 hay Tuấn Anh +3?',
      },
      ['Lan Anh', 'Tuấn Anh'],
    );
    // Hai tên liền nhau, hoặc model tự thêm "việt" trước "Nam".
    check({'Việt Nam cộng một': 'Việt +1, Nam +1?'}, ['Việt', 'Nam']);
    check({'Lan cộng năm': 'Lam +5?'}, ['Lam', 'Hùng']);
  });

  group('tên nghe nhầm thì hỏi lại', () {
    check({
      'vùng cộng chín': 'Hùng +9?',
      'thùng trừ mười lăm': 'Hùng -15?',
      'khung cộng hai': 'Hùng +2?',
      'li cộng ba': 'Linh +3?',
      'phi trừ một': 'Linh -1?',
      'may cộng hai mươi': 'Mai +20?',
      'Linh cộng hai mươi phút': 'Linh +20?',
      'dự Linh trừ tám': 'Linh -8?',
      'điểm cộng mười': 'unclear: Không có người chơi nào tên "điểm".',
    });
    check(
      {'nước cộng ba': 'Đức +3?', 'v cộng năm': 'Vy +5?'},
      ['Đức', 'Vy', 'Thảo'],
    );
    test('nhớ cách nghe nhầm đã được xác nhận', () {
      const players = [
        Player(id: 'h', name: 'Hùng'),
        Player(id: 'l', name: 'Linh'),
      ];
      ScoreCommand heard(Nicknames nicknames) =>
          parseCommand('vùng cộng ba', players, nicknames: nicknames)
              as ScoreCommand;
      expect(heard(const {}).guesses, {'vung\u0300': players.first});
      final key = heard(const {}).guesses.keys.single;
      expect(
        heard({
          key: {'h': trustedAfter - 1},
        }).needsConfirmation,
        isTrue,
      );
      final trusted = heard({
        key: {'h': trustedAfter},
      });
      expect(trusted.needsConfirmation, isFalse);
      expect(trusted.learned.values, [players.first]);
      // Từng là hai người khác nhau thì vẫn phải hỏi.
      expect(
        heard({
          key: {'h': trustedAfter, 'l': 1},
        }).needsConfirmation,
        isTrue,
      );
    });
  });

  group('câu nói tự nhiên', () {
    const names = ['Linh', 'Nam', 'Hùng', 'Trang'];
    const me = Player(id: 'Linh', name: 'Linh');
    const cases = {
      'cộng cho tôi năm điểm': 'Linh +5',
      'tổng cộng cho tôi năm điểm': 'Linh +5',
      'tôi bị trừ hai điểm': 'Linh -2',
      'cho tôi mười điểm': 'Linh +10',
      'cộng năm điểm cho Hùng': 'Hùng +5',
      'trừ hai điểm của Nam': 'Nam -2',
      'trừ Trang hai điểm': 'Trang -2',
      'ghi cho Hùng mười điểm': 'Hùng +10',
      'phạt Nam hai điểm': 'Nam -2',
      'Nam được mười điểm': 'Nam +10',
      'Hùng mất hai điểm': 'Hùng -2',
      'Nam thua năm': 'Nam -5?',
      'Nam thắng hai ván': 'unclear',
      'Nam và Hùng cộng năm': 'Nam +5, Hùng +5',
      'Hùng và Trang mỗi người trừ năm': 'Hùng -5, Trang -5',
      'Nam Hùng Trang trừ hai': 'Nam -2, Hùng -2, Trang -2?',
      'cả bàn trừ hai': 'Linh -2, Nam -2, Hùng -2, Trang -2',
      'Nam cộng sáu còn lại trừ hai': 'Nam +6, Linh -2, Hùng -2, Trang -2',
      'còn lại trừ hai': 'unclear',
      'Hùng trả Nam năm điểm': 'Hùng -5, Nam +5',
      'Nam ăn Hùng ba điểm': 'Nam +3, Hùng -3?',
      'cộng năm cho Nam trừ hai cho Hùng': 'Nam +5, Hùng -2',
      'nhầm, Nam cộng sáu': 'sửa Nam +6',
      'à nhầm rồi Hùng trừ hai': 'sửa Hùng -2',
      'sửa lại Trang cộng bảy': 'sửa Trang +7',
      'nhầm': 'no',
      'Linh thắng Nam thua': 'unclear',
      'Nam đánh con mười': 'unclear',
      'không cộng năm': 'unclear',
      'bọn mình cộng năm': 'unclear',
      'Hùng thứ hai': 'Hùng -2?',
    };
    cases.forEach((text, expected) {
      test(text, () => expect(run(text, names, me), startsWith(expected)));
      if (!expected.endsWith('?')) {
        test('$text: không hỏi lại', () {
          expect(run(text, names, me), isNot(endsWith('?')));
        });
      }
    });
    test('"tôi" phải hỏi lại khi không chắc ai nói', () {
      expect(run('tôi cộng ba', names, me, false), 'Linh +3?');
      expect(run('tôi cộng ba', names), 'who');
      expect(run('mình cộng ba', ['Minh', 'Nam'], me), startsWith('unclear'));
    });
  });

  test('tên và lệnh dạng NFD', () {
    expect(run('Hu\u0300ng co\u0323\u0302ng na\u0306m'), 'Hùng +5');
  });

  group('số', () {
    int? number(String text) => parseNumber(tokenize(text))?.value;
    const cases = {
      'mười một': 11,
      'mười lăm': 15,
      'hai mươi tư': 24,
      'hai mươi bốn': 24,
      'hai mốt': 21,
      'ba lăm': 35,
      'chín mươi chín': 99,
      'hai chục': 20,
      'một trăm linh năm': 105,
      'một trăm lẻ một': 101,
      'một trăm hai': 120,
      'một trăm mười': 110,
      'trăm rưỡi': 150,
      'hai trăm ba mươi mốt': 231,
      'một nghìn': 1000,
      'hai ngàn rưỡi': 2500,
      'một nghìn không trăm linh năm': 1005,
      'một nghìn hai trăm ba mươi tư': 1234,
      'không': null,
      'một hai': null,
      'mười mười': null,
      'trăm trăm': null,
      'nghìn nghìn': null,
      '1000000000': null,
    };
    cases.forEach((text, value) {
      test(text, () => expect(number(text), value));
    });
  });
}
