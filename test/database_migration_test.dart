import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/game_repository.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';

/// Upgrades a database that was created by an older app version.
///
/// `test/fixtures/schema_vN.sql` is the exact schema shipped in version N.
/// When you bump `schemaVersion`, dump the outgoing schema into a new fixture
/// first, then add a test here that upgrades from it.
void main() {
  String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

  /// An in-memory database that looks exactly like an install of [version],
  /// with [seed] SQL already applied.
  AppDatabase openLegacy({
    required int version,
    required String schema,
    required String seed,
  }) {
    return AppDatabase(
      NativeDatabase.memory(
        setup: (db) {
          // Only seed once; drift calls setup before running migrations.
          final current = db.select('PRAGMA user_version').first.columnAt(0);
          if (current != 0) {
            return;
          }
          db
            ..execute(schema)
            ..execute(seed)
            ..execute('PRAGMA user_version = $version');
        },
      ),
    );
  }

  test('v1 → v2 keeps an in-progress game and its turns', () async {
    final db = openLegacy(
      version: 1,
      schema: fixture('schema_v1.sql'),
      seed: '''
        INSERT INTO games (id, started_at, finished)
          VALUES ('g-1', 1767225600, 0);
        INSERT INTO players (game_id, name, seat_index, final_score)
          VALUES ('g-1', 'Ada', 0, 31), ('g-1', 'Ben', 1, 12);
        INSERT INTO turns (game_id, player_id, round, points, word)
          VALUES ('g-1', 1, 1, 24, 'QUIZ'), ('g-1', 2, 1, 12, NULL),
                 ('g-1', 1, 2, 7, 'CAT');
      ''',
    );
    addTearDown(db.close);

    final game = await GameRepository(db).loadActive();

    expect(game, isNotNull);
    expect(game!.players.map((p) => p.name), ['Ada', 'Ben']);
    expect(game.players.map((p) => p.score), [31, 12]);
    expect(game.history.map((t) => t.word), ['QUIZ', null, 'CAT']);
    expect(game.history.every((t) => t.kind == TurnKind.play), isTrue);
    expect(game.history.every((t) => t.tileMarks == null), isTrue);
    expect(game.round, 2);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, db.schemaVersion);
  });

  test('upgraded database accepts new-style turns', () async {
    final db = openLegacy(
      version: 1,
      schema: fixture('schema_v1.sql'),
      seed: '''
        INSERT INTO games (id, started_at, finished)
          VALUES ('g-1', 1767225600, 0);
        INSERT INTO players (game_id, name, seat_index)
          VALUES ('g-1', 'Ada', 0), ('g-1', 'Ben', 1);
      ''',
    );
    addTearDown(db.close);
    final repo = GameRepository(db);

    final game = await repo.addTurn(
      gameId: 'g-1',
      playerSeat: 0,
      points: 14,
      word: 'QUEEN',
      tileMarks: '._..?',
    );

    expect(game.history.single.tileMarks, '._..?');
    expect(game.players.first.score, 14);
  });

  test('settings saved before the upgrade survive it', () async {
    final db = openLegacy(
      version: 1,
      schema: fixture('schema_v1.sql'),
      seed: '''
        INSERT INTO settings_rows (id, theme_mode, dictionary_locale)
          VALUES (1, 'dark', 'british');
      ''',
    );
    addTearDown(db.close);

    final row = await db.select(db.settingsRows).getSingle();
    expect(row.themeMode, 'dark');
    expect(row.dictionaryLocale, 'british');
  });

  test('fresh install creates the latest schema', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final columns = await db.customSelect('PRAGMA table_info(turns)').get();
    final names = columns.map((c) => c.read<String>('name')).toSet();
    expect(names, containsAll(['tile_marks', 'kind']));
  });
}
