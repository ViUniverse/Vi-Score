import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../command/vietnamese_text.dart';
import '../domain/models.dart';

class DuplicatePlayerException implements Exception {
  const DuplicatePlayerException(this.name);

  final String name;
}

/// Lưu người chơi, ván và nhật ký điểm trong SQLite trên máy.
///
/// Điểm không được lưu trực tiếp mà cộng lại từ bảng `events`. Hoàn tác là
/// thêm một sự kiện `undo` trỏ tới sự kiện bị huỷ, nên nhật ký chỉ có ghi thêm
/// và mỗi dòng có id riêng, thuận cho việc đồng bộ sau này.
class ScoreStore {
  ScoreStore._(this._db);

  static const _uuid = Uuid();

  final Database _db;

  static Future<ScoreStore> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final db = await dbFactory.openDatabase(
      path ?? p.join(await dbFactory.getDatabasesPath(), 'vi_score.db'),
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            await db.execute('ALTER TABLE events ADD COLUMN batch_id TEXT');
          }
          if (from < 3) {
            await db.execute(
              'ALTER TABLE players ADD COLUMN is_me INTEGER NOT NULL DEFAULT 0',
            );
            await db.execute(_createNicknames);
          }
        },
      ),
    );
    return ScoreStore._(db);
  }

  static const _createNicknames = '''
      CREATE TABLE nicknames (
        heard TEXT NOT NULL,
        player_id TEXT NOT NULL REFERENCES players(id),
        confirmations INTEGER NOT NULL,
        PRIMARY KEY (heard, player_id)
      )''';

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE players (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        removed INTEGER NOT NULL DEFAULT 0,
        is_me INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE games (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT NOT NULL UNIQUE,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE events (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT NOT NULL UNIQUE,
        game_id TEXT NOT NULL REFERENCES games(id),
        type TEXT NOT NULL CHECK (type IN ('score', 'undo')),
        player_id TEXT REFERENCES players(id),
        delta INTEGER,
        target_id TEXT UNIQUE REFERENCES events(id),
        source_text TEXT,
        batch_id TEXT,
        created_at INTEGER NOT NULL
      )''');
    await db.execute(_createNicknames);
    await db.execute('CREATE INDEX events_by_game ON events(game_id)');
    await _insertGame(db);
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static Future<void> _insertGame(DatabaseExecutor db) =>
      db.insert('games', {'id': _uuid.v4(), 'created_at': _now});

  static Future<String> _currentGameId(DatabaseExecutor db) async =>
      (await db.query('games', orderBy: 'seq DESC', limit: 1)).first['id']!
          as String;

  static const _activeScores = '''
    FROM events e
    WHERE e.game_id = ? AND e.type = 'score'
      AND NOT EXISTS (SELECT 1 FROM events u WHERE u.target_id = e.id)''';

  Future<GameState> load() => _db.transaction((txn) async {
    final gameId = await _currentGameId(txn);
    final gameCount = Sqflite.firstIntValue(
      await txn.rawQuery('SELECT COUNT(*) FROM games'),
    )!;
    final players = await txn.query(
      'players',
      where: 'removed = 0',
      orderBy: 'seq',
    );
    final totals = await txn.rawQuery(
      'SELECT e.player_id, SUM(e.delta) AS total $_activeScores '
      'GROUP BY e.player_id',
      [gameId],
    );
    final nicknames = <String, Map<String, int>>{};
    for (final row in await txn.rawQuery(
      'SELECT n.* FROM nicknames n JOIN players p ON p.id = n.player_id '
      'WHERE p.removed = 0',
    )) {
      nicknames.putIfAbsent(
        row['heard']! as String,
        () => {},
      )[row['player_id']! as String] = row['confirmations']! as int;
    }
    final me = players.where((row) => row['is_me'] == 1).firstOrNull;
    return GameState(
      gameNumber: gameCount,
      players: players.map(_player).toList(),
      me: me == null ? null : _player(me),
      nicknames: nicknames,
      scores: {
        for (final row in totals)
          row['player_id']! as String: row['total']! as int,
      },
      canUndo:
          totals.isNotEmpty ||
          (gameCount > 1 && !await _hasEvents(txn, gameId)),
    );
  });

  static Player _player(Map<String, Object?> row) =>
      Player(id: row['id']! as String, name: row['name']! as String);

  static Future<bool> _hasEvents(DatabaseExecutor db, String gameId) async =>
      (await db.query(
        'events',
        where: 'game_id = ?',
        whereArgs: [gameId],
        limit: 1,
      )).isNotEmpty;

  /// Thêm người chơi. Người từng bị xoá mà thêm lại đúng tên thì giữ điểm cũ.
  Future<void> addPlayer(String name) => _db.transaction((txn) async {
    final clean = _cleanName(name);
    final existing = await _findByName(txn, clean);
    if (existing == null) {
      await txn.insert('players', {
        'id': _uuid.v4(),
        'name': clean,
        'created_at': _now,
      });
    } else if (existing['removed'] == 1) {
      await txn.update(
        'players',
        {'removed': 0, 'name': clean},
        where: 'id = ?',
        whereArgs: [existing['id']],
      );
    } else {
      throw DuplicatePlayerException(clean);
    }
  });

  Future<void> renamePlayer(String id, String name) =>
      _db.transaction((txn) async {
        final clean = _cleanName(name);
        final existing = await _findByName(txn, clean, activeOnly: true);
        if (existing != null && existing['id'] != id) {
          throw DuplicatePlayerException(clean);
        }
        await txn.update(
          'players',
          {'name': clean},
          where: 'id = ?',
          whereArgs: [id],
        );
        // Tên mới thì nghe nhầm kiểu khác.
        await txn.delete('nicknames', where: 'player_id = ?', whereArgs: [id]);
      });

  Future<void> removePlayer(String id) => _db.update(
    'players',
    {'removed': 1, 'is_me': 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Ghi nhớ "tôi" là ai; null để quên đi.
  Future<void> setMe(String? id) => _db.transaction((txn) async {
    await txn.update('players', {'is_me': 0});
    if (id != null) {
      await txn.update(
        'players',
        {'is_me': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  });

  /// Người chơi vừa xác nhận [heard] đúng là tên của người này.
  Future<void> confirmNickname(String heard, String playerId) =>
      _db.transaction((txn) async {
        await txn.insert('nicknames', {
          'heard': heard,
          'player_id': playerId,
          'confirmations': 0,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.rawUpdate(
          'UPDATE nicknames SET confirmations = confirmations + 1 '
          'WHERE heard = ? AND player_id = ?',
          [heard, playerId],
        );
      });

  Future<void> forgetNickname(String heard, String playerId) => _db.delete(
    'nicknames',
    where: 'heard = ? AND player_id = ?',
    whereArgs: [heard, playerId],
  );

  static String _cleanName(String name) {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) throw ArgumentError.value(name, 'name', 'trống');
    return clean;
  }

  static Future<Map<String, Object?>?> _findByName(
    DatabaseExecutor db,
    String name, {
    bool activeOnly = false,
  }) async {
    // Người đang chơi được ưu tiên hơn người đã xoá có cùng tên.
    final rows = await db.query(
      'players',
      where: activeOnly ? 'removed = 0' : null,
      orderBy: 'removed, seq DESC',
    );
    final key = toneKey(name);
    for (final row in rows) {
      if (toneKey(row['name']! as String) == key) return row;
    }
    return null;
  }

  /// Ghi tất cả [changes] hoặc không ghi gì. [replacesLast]: huỷ lần ghi trước
  /// trong cùng một bước. Trả về mô tả phần đã huỷ, null nếu không huỷ gì.
  Future<String?> addScores(
    List<ScoreChange> changes, {
    String? sourceText,
    bool replacesLast = false,
  }) => _db.transaction((txn) async {
    final gameId = await _currentGameId(txn);
    final replaced = replacesLast ? await _undoLastScores(txn, gameId) : null;
    final batchId = _uuid.v4();
    for (final change in changes) {
      await txn.insert('events', {
        'id': _uuid.v4(),
        'game_id': gameId,
        'type': 'score',
        'player_id': change.player.id,
        'delta': change.delta,
        'source_text': sourceText,
        'batch_id': batchId,
        'created_at': _now,
      });
    }
    return replaced;
  });

  Future<void> startNewGame() => _db.transaction(_insertGame);

  /// Huỷ lần ghi điểm cuối, gồm mọi người chơi trong cùng một câu lệnh. Nếu vừa mở ván mới và chưa ghi gì thì quay lại ván
  /// trước. Trả về mô tả việc đã huỷ, hoặc null nếu không có gì để huỷ.
  Future<String?> undo() => _db.transaction((txn) async {
    final gameId = await _currentGameId(txn);
    final undone = await _undoLastScores(txn, gameId);
    if (undone != null) return undone;
    final gameCount = Sqflite.firstIntValue(
      await txn.rawQuery('SELECT COUNT(*) FROM games'),
    )!;
    if (gameCount > 1 && !await _hasEvents(txn, gameId)) {
      await txn.delete('games', where: 'id = ?', whereArgs: [gameId]);
      return 'ván mới';
    }
    return null;
  });

  static Future<String?> _undoLastScores(
    DatabaseExecutor txn,
    String gameId,
  ) async {
    // Điểm ghi từ bản cũ không có batch_id, nên huỷ từng dòng.
    const batch = 'COALESCE(e.batch_id, e.id)';
    final last = await txn.rawQuery(
      'SELECT e.id, e.delta, '
      '(SELECT name FROM players WHERE id = e.player_id) AS name '
      '$_activeScores AND $batch = '
      '(SELECT $batch $_activeScores ORDER BY e.seq DESC LIMIT 1) '
      'ORDER BY e.seq',
      [gameId, gameId],
    );
    if (last.isEmpty) return null;
    for (final event in last) {
      await txn.insert('events', {
        'id': _uuid.v4(),
        'game_id': gameId,
        'type': 'undo',
        'target_id': event['id'],
        'created_at': _now,
      });
    }
    return [
      for (final event in last)
        '${event['name']} ${formatDelta(event['delta']! as int)}',
    ].join(', ');
  }

  Future<void> close() => _db.close();
}
