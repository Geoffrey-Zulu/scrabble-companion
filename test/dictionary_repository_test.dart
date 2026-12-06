import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/dictionary_repository.dart';

void main() {
  late AppDatabase db;
  late LookupHistoryRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LookupHistoryRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('lookups within the same second stay newest first', () async {
    for (final word in ['AA', 'AB', 'AD', 'AE', 'AG', 'AH', 'AI']) {
      await repo.record(word: word, valid: true);
    }

    final recent = await repo.recent();
    expect(recent.map((e) => e.word), ['AI', 'AH', 'AG', 'AE', 'AD', 'AB']);
  });

  test('looking a word up again moves it to the top', () async {
    await repo.record(word: 'QI', valid: true);
    await repo.record(word: 'QIN', valid: false);
    await repo.record(word: 'QI', valid: true);

    final recent = await repo.recent();
    expect(recent.map((e) => e.word), ['QI', 'QIN']);
  });
}
