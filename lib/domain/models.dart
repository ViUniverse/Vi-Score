class Player {
  const Player({required this.id, required this.name});

  final String id;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is Player && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Player($name)';
}

/// Một thay đổi điểm: [player] được cộng [delta] (âm nếu bị trừ).
class ScoreChange {
  const ScoreChange(this.player, this.delta);

  final Player player;
  final int delta;

  @override
  bool operator ==(Object other) =>
      other is ScoreChange && other.player == player && other.delta == delta;

  @override
  int get hashCode => Object.hash(player, delta);

  @override
  String toString() => '${player.name} ${formatDelta(delta)}';
}

/// Trạng thái của ván đang chơi, tính ra từ nhật ký sự kiện.
class GameState {
  const GameState({
    required this.gameNumber,
    required this.players,
    required this.scores,
    required this.canUndo,
  });

  static const empty = GameState(
    gameNumber: 1,
    players: [],
    scores: {},
    canUndo: false,
  );

  final int gameNumber;
  final List<Player> players;
  final Map<String, int> scores;
  final bool canUndo;

  /// Chưa có người chơi và chưa ghi gì: app vừa được cài.
  bool get isFresh => gameNumber == 1 && players.isEmpty && !canUndo;

  int scoreOf(Player player) => scores[player.id] ?? 0;
}

String formatDelta(int delta) => delta > 0 ? '+$delta' : '$delta';
