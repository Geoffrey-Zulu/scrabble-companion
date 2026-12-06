import '../domain/recent_game_summary.dart';

/// The one place game dates, durations, and winner names become display text.
abstract final class GameFormat {
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Dec 6".
  static String shortDate(DateTime date) =>
      '${_months[date.month - 1]} ${date.day}';

  /// "12 min" or "1 hr 5 min"; never less than a minute.
  static String duration(Duration duration) {
    final minutes = (duration.inSeconds / 60).round().clamp(1, 9999);
    return minutes >= 60
        ? '${minutes ~/ 60} hr ${minutes % 60} min'
        : '$minutes min';
  }

  /// "Ada", "Ada & Ben", "Ada, Ben & Cy" (or with [and] in place of "&").
  static String names(List<String> names, {String and = '&'}) {
    if (names.length <= 1) {
      return names.join();
    }
    final head = names.sublist(0, names.length - 1).join(', ');
    return '$head $and ${names.last}';
  }

  /// Main line of a recent game row: the winner, or the tied names.
  static String recentTitle(RecentGameSummary game) => names(game.winners);

  /// Second line of a recent game row, e.g. "Tie · Dec 6 · 32 min".
  static String recentSubtitle(RecentGameSummary game) {
    final when = '${shortDate(game.endedAt)} · ${duration(game.duration)}';
    return game.isTie ? 'Tie · $when' : when;
  }
}
