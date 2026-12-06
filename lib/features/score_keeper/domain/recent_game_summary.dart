/// A finished game as listed under Recent games. Display formatting lives in
/// `GameFormat` (presentation), not here.
class RecentGameSummary {
  const RecentGameSummary({
    required this.id,
    required this.winners,
    required this.score,
    required this.endedAt,
    required this.duration,
  });

  final String id;

  /// The winner's name, or every tied player's name, in seat order.
  final List<String> winners;

  /// The winning final score (shared by everyone in [winners] on a tie).
  final int score;

  final DateTime endedAt;
  final Duration duration;

  bool get isTie => winners.length > 1;
}
