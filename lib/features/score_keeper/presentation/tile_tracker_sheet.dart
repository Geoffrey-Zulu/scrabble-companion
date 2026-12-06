import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/content/tile_set.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/sc_bottom_sheet.dart';
import '../domain/tiles.dart';

Future<void> showTileTrackerSheet(BuildContext context, TileTracker tracker) {
  return showScBottomSheet<void>(
    context: context,
    builder: (context) => _TileTrackerSheet(tracker: tracker),
  );
}

class _TileTrackerSheet extends StatelessWidget {
  const _TileTrackerSheet({required this.tracker});

  final TileTracker tracker;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return ScBottomSheetBody(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tiles', style: textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              tracker.hasData
                  ? '${tracker.inBag} in the bag · ${tracker.unplayed} not on the board yet'
                  : 'Type the word for each turn to track tiles.',
              style: textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 18),
            Text(
              'BLANKS',
              style: textTheme.labelMedium?.copyWith(color: colors.faint),
            ),
            const SizedBox(height: 8),
            for (final blank in tracker.blanksPlayed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    BlankTile(letter: blank.letter),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${blank.playerName} · ${blank.word}',
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            for (var i = 0; i < tracker.unseenBlanks; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const BlankTile(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Not played yet',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'NOT ON THE BOARD',
              style: textTheme.labelMedium?.copyWith(color: colors.faint),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in tracker.unseen.entries)
                  _CountTile(letter: entry.key, count: entry.value),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Counted from the words you enter. Mark letters that were '
              'already on the board so they aren’t counted twice.',
              style: textTheme.bodySmall?.copyWith(color: colors.faint),
            ),
          ],
        ),
      ),
    );
  }
}

/// A blank tile showing the letter it stands for, or `?` while unplayed.
class BlankTile extends StatelessWidget {
  const BlankTile({this.letter, this.size = 30, super.key});

  final String? letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final played = letter != null;
    return Semantics(
      label: played ? 'Blank played as $letter' : 'Blank not played yet',
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: played ? colors.accentSoft : colors.field,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: played ? colors.accent : colors.line,
            width: 1.5,
          ),
        ),
        child: ExcludeSemantics(
          child: Text(
            letter ?? '?',
            style: TextStyle(
              fontSize: size * 0.5,
              fontWeight: FontWeight.w700,
              color: played ? colors.accent : colors.faint,
            ),
          ),
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.letter, required this.count});

  final String letter;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final gone = count == 0;
    final full = count == TileSet.distribution[letter];
    // Tight line height (the sheet's default text style is 1.5) and a tile
    // that grows with the text size, so the count never spills onto the
    // next row. FittedBox is the backstop for extreme text sizes.
    final double side = math.max(
      44,
      MediaQuery.textScalerOf(context).scale(16 + 11) + 10,
    );
    return Semantics(
      label: '$letter: $count left',
      child: ExcludeSemantics(
        child: Container(
          width: side,
          height: side,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: gone ? colors.bg : colors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.line),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  letter,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: gone ? colors.faint : colors.ink,
                    decoration: gone ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1,
                    color: full ? colors.faint : colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
