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
    await game.runCommand('Linh cộng mười, Lan trừ hai');
    expect(scores(), {'Linh': 0, 'Nam': 0});
    expect(game.message, 'Không có người chơi nào tên "lan".');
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
