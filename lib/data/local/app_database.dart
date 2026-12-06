import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class SettingsRows extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get themeMode => text().withDefault(const Constant('system'))();
  TextColumn get textScale => text().withDefault(const Constant('medium'))();
  IntColumn get warnAtSeconds => integer().withDefault(const Constant(10))();
  TextColumn get soundMode => text().withDefault(const Constant('soundA'))();
  RealColumn get soundVolume => real().withDefault(const Constant(0.8))();
  BoolColumn get hapticsEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get dictionaryLocale =>
      text().withDefault(const Constant('northAmerican'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FavoriteWords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get word => text()();
  TextColumn get lexicon => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class RecentLookups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get word => text()();
  BoolColumn get valid => boolean()();
  DateTimeColumn get lookedUpAt => dateTime().withDefault(currentDateAndTime)();
}

class Games extends Table {
  TextColumn get id => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  BoolColumn get finished => boolean().withDefault(const Constant(false))();
  IntColumn get durationMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'players_game_id', columns: {#gameId})
class Players extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get gameId => text().references(Games, #id)();
  TextColumn get name => text()();
  IntColumn get seatIndex => integer()();
  IntColumn get finalScore => integer().withDefault(const Constant(0))();
}

@TableIndex(name: 'turns_game_id', columns: {#gameId})
class Turns extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get gameId => text().references(Games, #id)();
  IntColumn get playerId => integer().references(Players, #id)();
  IntColumn get round => integer()();
  IntColumn get points => integer()();
  TextColumn get word => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// v2: per-letter marks for [word] (blank / already on board).
  TextColumn get tileMarks => text().nullable()();

  /// v2: 'play' or 'leftover' (end-of-game rack adjustment).
  TextColumn get kind => text().withDefault(const Constant('play'))();
}

@DriftDatabase(
  tables: [SettingsRows, FavoriteWords, RecentLookups, Games, Players, Turns],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  /// Bump on every schema change, add an `if (from < N)` step below, and add a
  /// case to `test/database_migration_test.dart` (dump the old schema into
  /// `test/fixtures/` first).
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Guarded so a half-applied upgrade (or a dev build that already has
        // the columns) can't fail with "duplicate column name".
        final existing = await _columnNames('turns');
        if (!existing.contains(turns.tileMarks.name)) {
          await m.addColumn(turns, turns.tileMarks);
        }
        if (!existing.contains(turns.kind.name)) {
          await m.addColumn(turns, turns.kind);
        }
      }
    },
    beforeOpen: (details) async {
      // The game_id indexes arrived after v2 was already on dev devices, so
      // create them on every open: covers fresh installs, v1 upgrades, and
      // v2 databases that predate them.
      await customStatement(
        'CREATE INDEX IF NOT EXISTS players_game_id ON players (game_id)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS turns_game_id ON turns (game_id)',
      );
    },
  );

  Future<Set<String>> _columnNames(String table) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return {for (final row in rows) row.read<String>('name')};
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'scrabble_companion');
  }
}
