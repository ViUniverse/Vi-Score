import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vi_score/data/score_store.dart';
import 'package:vi_score/game_controller.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late ScoreStore store;
  late GameController game;

  Future<void> open() async {
    store = await ScoreStore.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'test.db'),
    );
    game = GameController(store);
    await game.load();
  }

  Map<String, int> scores() => {
    for (final player in game.state.players)
      player.name: game.state.scoreOf(player),
  };

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vi_score');
    await open();
    await game.addPlayer('Linh');
    await game.addPlayer('Nam');
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('điểm còn nguyên sau khi mở lại app', () async {
    await game.runCommand('Linh cộng mười, Nam trừ hai');
    expect(game.message, 'Linh +10 (tổng 10), Nam -2 (tổng -2)');
    await store.close();
    await open();
    expect(scores(), {'Linh': 10, 'Nam': -2});
  });

  test('hoàn tác từng câu lệnh rồi báo hết', () async {
    await game.runCommand('Linh cộng một');
    await game.runCommand('Linh cộng mười, Nam trừ hai');
    await game.runCommand('hoàn tác');
    expect(game.message, 'Đã huỷ Linh +10, Nam -2.');
    expect(scores(), {'Linh': 1, 'Nam': 0});
    await game.runCommand('hoàn tác');
    expect(scores(), {'Linh': 0, 'Nam': 0});
    expect(game.state.canUndo, isFalse);
    await game.runCommand('hoàn tác');
    expect(game.message, 'Không có gì để hoàn tác.');
  });

  test('mở được dữ liệu của bản cũ', () async {
    await game.runCommand('Linh cộng mười, Nam trừ hai');
    await store.close();
    final old = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, 'test.db'),
    );
    await old.execute('ALTER TABLE events DROP COLUMN batch_id');
    await old.execute('ALTER TABLE players DROP COLUMN is_me');
    await old.execute('DROP TABLE nicknames');
    await old.setVersion(1);
    await old.close();

    await open();
    expect(scores(), {'Linh': 10, 'Nam': -2});
    await game.runCommand('hoàn tác');
    expect(scores(), {'Linh': 10, 'Nam': 0});
  });

  test('ván mới về 0 và hoàn tác được', () async {
    await game.runCommand('Linh cộng mười');
    await game.runCommand('ván mới');
    expect(game.state.gameNumber, 2);
    expect(scores(), {'Linh': 0, 'Nam': 0});
    await game.runCommand('hoàn tác');
    expect(game.state.gameNumber, 1);
    expect(scores(), {'Linh': 10, 'Nam': 0});
  });

  test('câu chưa rõ không ghi phần nào', () async {
    await game.runCommand('Linh cộng mười, Khoa trừ hai');
    expect(scores(), {'Linh': 0, 'Nam': 0});
    expect(game.message, 'Không có người chơi nào tên "khoa".');
  });

  test('lệnh phải đoán chỉ ghi sau khi xác nhận', () async {
    await game.runCommand('Lin cộng năm');
    expect(game.pending, isNotNull);
    expect(scores()['Linh'], 0);
    await game.runCommand('đúng');
    expect(scores()['Linh'], 5);
    expect(game.pending, isNull);

    await game.runCommand('Lin cộng năm');
    await game.runCommand('không phải');
    await game.runCommand('đúng');
    expect(game.message, 'Không có gì đang chờ xác nhận.');
    expect(scores()['Linh'], 5);
  });

  test('xác nhận ba lần thì thôi hỏi, hoàn tác thì hỏi lại', () async {
    for (var i = 0; i < 3; i++) {
      await game.runCommand('phi cộng một');
      expect(game.pending, isNotNull);
      await game.confirmPending();
    }
    await game.runCommand('phi cộng một');
    expect(game.pending, isNull);
    expect(scores()['Linh'], 4);

    await game.undo();
    await game.runCommand('phi cộng một');
    expect(game.pending, isNotNull);
    await game.runCommand('không phải');
    expect(game.state.nicknames, isEmpty);
    expect(scores()['Linh'], 3);
  });

  test('hỏi "tôi" là ai một lần rồi nhớ', () async {
    await game.runCommand('cộng cho tôi năm điểm');
    expect(game.isAskingMe, isTrue);
    expect(scores(), {'Linh': 0, 'Nam': 0});
    await game.runCommand('tôi là Nam');
    expect(scores()['Nam'], 5);

    await store.close();
    await open();
    await game.runCommand('tôi trừ hai');
    expect(scores()['Nam'], 3);
    await game.runCommand('tôi trừ hai', ownVoice: false);
    expect(game.pending, isNotNull);

    await game.removePlayer(game.state.me!);
    expect(game.state.me, isNull);
  });

  test('đang hỏi "tôi" là ai mà nói lệnh khác thì chạy lệnh đó', () async {
    await game.runCommand('tôi cộng năm');
    await game.runCommand('Linh cộng một');
    expect(game.isAskingMe, isFalse);
    expect(scores(), {'Linh': 1, 'Nam': 0});
  });

  test('"nhầm" thay cho lần ghi vừa rồi', () async {
    await game.runCommand('Linh cộng một');
    await game.runCommand('Nam cộng năm');
    await game.runCommand('nhầm, xyz');
    await game.runCommand('nhầm, Nam cộng sáu');
    expect(scores(), {'Linh': 1, 'Nam': 6});
    expect(game.message, 'Nam +6 (tổng 6), đã huỷ Nam +5');

    await game.runCommand('nhầm, phi cộng hai');
    expect(game.message, 'Sửa lại thành Linh +2?');
    expect(scores(), {'Linh': 1, 'Nam': 6});
    await game.confirmPending();
    expect(scores(), {'Linh': 3, 'Nam': 0});
  });

  test('"nhầm" không huỷ điểm cũ khi câu trước chưa ghi được', () async {
    await game.runCommand('Linh cộng một');
    await game.runCommand('Khoa cộng năm');
    await game.runCommand('nhầm, Nam cộng năm');
    expect(game.pending, isNotNull);
    await game.confirmPending();
    expect(scores(), {'Linh': 1, 'Nam': 5});

    await game.runCommand('phi cộng năm');
    await game.runCommand('nhầm, Nam cộng một');
    expect(scores(), {'Linh': 1, 'Nam': 6});
  });

  test('đông người thì đọc gọn', () async {
    await game.addPlayer('Hùng');
    await game.runCommand('cả bàn trừ hai');
    expect(game.message, 'Cả bàn -2');
    await game.runCommand('Nam cộng sáu còn lại trừ hai');
    expect(game.message, 'Nam +6, Linh -2, Hùng -2');
    await game.runCommand('hoàn tác');
    expect(scores(), {'Linh': -2, 'Nam': -2, 'Hùng': -2});
  });

  test('thiếu số thì chỉ cần nói nốt số', () async {
    await game.runCommand('Linh cộng');
    expect(game.message, 'Linh cộng mấy?');
    expect(game.awaitsReply, isTrue);
    await game.runCommand('bảy');
    expect(scores()['Linh'], 7);
    await game.runCommand('bảy');
    expect(scores()['Linh'], 7);
  });

  test('trùng tên, đổi tên, xoá rồi thêm lại', () async {
    expect(await game.addPlayer(' linh '), 'Đã có người chơi tên linh.');
    expect(await game.addPlayer('  '), 'Nhập tên người chơi.');

    await game.runCommand('Nam cộng ba');
    final nam = game.state.players.last;
    expect(await game.renamePlayer(nam, 'Linh'), isNotNull);
    expect(await game.renamePlayer(nam, 'Nam Anh'), isNull);
    expect(scores(), {'Linh': 0, 'Nam Anh': 3});

    await game.removePlayer(nam);
    expect(scores(), {'Linh': 0});
    await game.addPlayer('Nam Anh');
    expect(scores(), {'Linh': 0, 'Nam Anh': 3});
  });

  test('bấm nhanh liên tiếp không mất điểm', () async {
    await Future.wait([
      for (var i = 0; i < 20; i++) game.runCommand('Linh cộng một'),
    ]);
    expect(scores()['Linh'], 20);
  });
}
