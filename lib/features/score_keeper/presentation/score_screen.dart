import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design/design.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/widgets/sc_buttons.dart';
import '../../timer/presentation/mini_timer_bar.dart';
import '../application/game_notifier.dart';
import '../domain/game_models.dart';
import '../domain/tiles.dart';
import 'add_score_sheet.dart';
import 'end_game_sheet.dart';
import 'tile_marker.dart';
import 'tile_tracker_sheet.dart';

class ScoreScreen extends ConsumerWidget {
  const ScoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final asyncGame = ref.watch(gameProvider);

    return asyncGame.when(
      loading: () => Scaffold(
        backgroundColor: colors.bg,
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) {
        debugPrint('Score screen could not load the game: $error');
        return _LoadError(
          onHome: () {
            ref.read(hapticsServiceProvider).selection();
            context.go('/home');
          },
        );
      },
      data: (game) {
        if (game == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              context.go('/home');
            }
          });
          return Scaffold(backgroundColor: colors.bg);
        }
        // Finished games are handed off to /game/winner — hold a quiet frame.
        if (game.finished) {
          return Scaffold(backgroundColor: colors.bg);
        }
        return _ScoreBody(game: game);
      },
    );
  }
}

class _ScoreBody extends ConsumerWidget {
  const _ScoreBody({required this.game});

  final ActiveGame game;

  Future<void> _addFor(
    BuildContext context,
    WidgetRef ref,
    GamePlayer p,
  ) async {
    final tracker = TileTracker.fromGame(game);
    final result = await showAddScoreSheet(
      context: context,
      player: p,
      round: game.round,
      blanksAvailable: tracker.unseenBlanks,
    );
    if (result == null) {
      return;
    }
    await ref.read(hapticsServiceProvider).medium();
    await ref
        .read(gameProvider.notifier)
        .addScore(
          playerSeat: p.seatIndex,
          points: result.points,
          word: result.word,
          tileMarks: result.tileMarks,
        );
  }

  Future<void> _editTurn(
    BuildContext context,
    WidgetRef ref,
    GameTurn turn,
  ) async {
    final player = game.players.firstWhere(
      (p) => p.seatIndex == turn.playerSeat,
    );
    // This turn's own blanks are free to re-mark while editing it.
    final blanksAvailable =
        TileTracker.fromGame(game).unseenBlanks +
        TileMarks.blankCount(turn.tileMarks);
    final result = await showAddScoreSheet(
      context: context,
      player: player,
      round: turn.round,
      initialPoints: turn.points,
      initialWord: turn.word,
      initialTileMarks: turn.tileMarks,
      blanksAvailable: blanksAvailable,
      submitLabel: 'Save',
      titleOverride: "Edit ${turn.playerName}'s turn",
    );
    if (result == null || turn.dbId == null) {
      return;
    }
    await ref.read(hapticsServiceProvider).selection();
    await ref
        .read(gameProvider.notifier)
        .editTurn(
          turnId: turn.dbId!,
          points: result.points,
          word: result.word,
          tileMarks: result.tileMarks,
        );
  }

  Future<void> _end(BuildContext context, WidgetRef ref) async {
    await ref.read(hapticsServiceProvider).selection();
    if (!context.mounted) {
      return;
    }
    final settlement = await showEndGameSheet(context, players: game.players);
    if (settlement == null) {
      return;
    }
    final finished = await ref
        .read(gameProvider.notifier)
        .endGame(settlement: settlement);
    if (finished != null && context.mounted) {
      context.go('/game/winner', extra: finished);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final columns = game.players.length <= 4 ? 2 : 3;
    final tracker = TileTracker.fromGame(game);

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Column(
          children: [
            const MiniTimerBar(forceVisible: true),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () {
                      ref.read(hapticsServiceProvider).selection();
                      context.go('/home');
                    },
                    child: const Text('Home'),
                  ),
                  Expanded(
                    child: Text(
                      'Round ${game.round}',
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: game.history.isEmpty
                        ? null
                        : () {
                            ref.read(hapticsServiceProvider).selection();
                            ref.read(gameProvider.notifier).undo();
                          },
                    child: const Text('Undo'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  _PlayerGrid(
                    columns: columns,
                    // Keeps the familiar near-square tiles at normal text
                    // sizes; tiles grow past this when their content needs it.
                    aspectRatio: columns == 3 ? 0.85 : 1.05,
                    children: [
                      for (final player in game.players)
                        _PlayerTile(
                          player: player,
                          isLeader:
                              player.seatIndex == game.leaderSeat &&
                              game.players.any((p) => p.score > 0),
                          onAdd: () => _addFor(context, ref, player),
                          ref: ref,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _TilesCard(
                    tracker: tracker,
                    onTap: () {
                      ref.read(hapticsServiceProvider).selection();
                      showTileTrackerSheet(context, tracker);
                    },
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'ROUND HISTORY',
                    style: textTheme.labelMedium?.copyWith(color: colors.faint),
                  ),
                  if (game.history.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 4),
                      child: Text(
                        'Tap a turn to edit',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.faint,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  if (game.history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Tap Add on a player to log a turn.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    )
                  else
                    for (final turn in game.history.reversed)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            ref.read(hapticsServiceProvider).selection();
                            _editTurn(context, ref, turn);
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 4,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  'R${turn.round}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.faint,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: _TurnLabel(turn: turn)),
                                Text(
                                  turn.points >= 0
                                      ? '+${turn.points}'
                                      : '${turn.points}',
                                  style: textTheme.titleMedium?.copyWith(
                                    color: turn.points < 0
                                        ? colors.invalid
                                        : null,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: ScSecondaryButton(
                label: 'End game',
                expanded: true,
                onPressed: () => _end(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Ada · QUEEN" with blank letters highlighted; rack adjustments read as
/// "Ada · tiles left QZ".
class _TurnLabel extends StatelessWidget {
  const _TurnLabel({required this.turn});

  final GameTurn turn;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final style = Theme.of(context).textTheme.bodyMedium;
    final word = turn.word;
    final List<InlineSpan> detail;
    if (!turn.isPlay) {
      detail = [
        TextSpan(
          text: word == null ? ' · went out' : ' · tiles left $word',
          style: TextStyle(color: colors.muted),
        ),
      ];
    } else if (word == null || word.isEmpty) {
      detail = const [];
    } else {
      detail = [
        const TextSpan(text: ' · '),
        ...markedWordSpans(context, word: word, tileMarks: turn.tileMarks),
      ];
    }
    return Text.rich(
      TextSpan(text: turn.playerName, children: detail),
      style: style,
    );
  }
}

/// Both blanks at a glance (what each stands for) plus tiles left in the bag.
class _TilesCard extends StatelessWidget {
  const _TilesCard({required this.tracker, required this.onTap});

  final TileTracker tracker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final blanks = [
      for (final blank in tracker.blanksPlayed) blank.letter,
      for (var i = 0; i < tracker.unseenBlanks; i++) null,
    ];
    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.line),
          ),
          child: Row(
            children: [
              Text(
                'BLANKS',
                style: textTheme.labelMedium?.copyWith(color: colors.faint),
              ),
              const SizedBox(width: 10),
              for (final letter in blanks) ...[
                BlankTile(letter: letter, size: 28),
                const SizedBox(width: 6),
              ],
              // Expanded + ellipsis: narrow phones and large text sizes must
              // never overflow this row.
              Expanded(
                child: Text(
                  tracker.hasData ? '${tracker.inBag} in bag' : 'Track tiles',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(color: colors.muted),
                ),
              ),
              Icon(Icons.chevron_right, color: colors.faintIcon, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// Player tiles in rows of [columns]. Each row is as tall as its tallest
/// tile's content (at least `width / aspectRatio`), so large text sizes or
/// five or six players grow the tiles instead of overflowing them.
class _PlayerGrid extends StatelessWidget {
  const _PlayerGrid({
    required this.columns,
    required this.aspectRatio,
    required this.children,
  });

  final int columns;
  final double aspectRatio;
  final List<Widget> children;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth =
            (constraints.maxWidth - _gap * (columns - 1)) / columns;
        final minHeight = tileWidth / aspectRatio;
        return Column(
          children: [
            for (var start = 0; start < children.length; start += columns) ...[
              if (start > 0) const SizedBox(height: _gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = start; i < start + columns; i++) ...[
                      if (i > start) const SizedBox(width: _gap),
                      Expanded(
                        child: i < children.length
                            ? ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: minHeight,
                                ),
                                child: children[i],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Shown when the game can't be read; always offers a way back home.
class _LoadError extends StatelessWidget {
  const _LoadError({required this.onHome});

  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.pageX),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Couldn’t load this game',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Something went wrong while opening it. Head back home '
                  'and try again.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(color: colors.muted),
                ),
                const SizedBox(height: AppSpacing.card),
                ScPrimaryButton(
                  label: 'Back to Home',
                  expanded: true,
                  onPressed: onHome,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({
    required this.player,
    required this.isLeader,
    required this.onAdd,
    required this.ref,
  });

  final GamePlayer player;
  final bool isLeader;
  final VoidCallback onAdd;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: isLeader ? colors.accent : colors.line,
          width: isLeader ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
                ),
                if (isLeader)
                  Icon(
                    Icons.emoji_events_outlined,
                    size: 16,
                    color: colors.accent,
                    semanticLabel: 'Leader',
                  ),
              ],
            ),
            const Spacer(),
            const SizedBox(height: 4),
            // One line, shrunk to fit: three-digit scores in narrow tiles or
            // at large text sizes must never wrap.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${player.score}',
                maxLines: 1,
                softWrap: false,
                style: textTheme.displaySmall?.copyWith(
                  fontSize: 34,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: colors.field,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () {
                  ref.read(hapticsServiceProvider).selection();
                  onAdd();
                },
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Center(
                      child: Text(
                        'Add',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
