import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/recent_game_summary.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/game_format.dart';

void main() {
  test('shortDate', () {
    expect(GameFormat.shortDate(DateTime(2026, 12, 6)), 'Dec 6');
    expect(GameFormat.shortDate(DateTime(2026, 1, 31)), 'Jan 31');
  });

  test('duration rounds to minutes, never below one', () {
    expect(GameFormat.duration(Duration.zero), '1 min');
    expect(GameFormat.duration(const Duration(seconds: 89)), '1 min');
    expect(GameFormat.duration(const Duration(minutes: 32)), '32 min');
    expect(GameFormat.duration(const Duration(minutes: 65)), '1 hr 5 min');
  });

  test('names joins with commas and a final conjunction', () {
    expect(GameFormat.names(const []), '');
    expect(GameFormat.names(const ['Ada']), 'Ada');
    expect(GameFormat.names(const ['Ada', 'Ben']), 'Ada & Ben');
    expect(GameFormat.names(const ['Ada', 'Ben', 'Cy']), 'Ada, Ben & Cy');
    expect(GameFormat.names(const ['Ada', 'Ben'], and: 'and'), 'Ada and Ben');
  });

  test('recent rows show the winner, or the tie', () {
    final win = RecentGameSummary(
      id: 'a',
      winners: const ['Ada'],
      score: 312,
      endedAt: DateTime(2026, 12, 6, 21),
      duration: const Duration(minutes: 48),
    );
    expect(GameFormat.recentTitle(win), 'Ada');
    expect(GameFormat.recentSubtitle(win), 'Dec 6 · 48 min');

    final tie = RecentGameSummary(
      id: 'b',
      winners: const ['Ada', 'Ben'],
      score: 300,
      endedAt: DateTime(2026, 12, 5, 21),
      duration: const Duration(minutes: 75),
    );
    expect(tie.isTie, isTrue);
    expect(GameFormat.recentTitle(tie), 'Ada & Ben');
    expect(GameFormat.recentSubtitle(tie), 'Tie · Dec 5 · 1 hr 15 min');
  });
}
