import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/content/tile_set.dart';
import '../../../core/design/design.dart';
import '../domain/tiles.dart';

/// Letter tiles for the entered word. Tap a letter to mark it as a blank or as
/// a tile that was already on the board (pick which with the chips).
class TileMarker extends StatelessWidget {
  const TileMarker({
    required this.word,
    required this.marks,
    required this.mode,
    required this.blanksLeft,
    required this.onModeChanged,
    required this.onToggle,
    super.key,
  });

  final String word;
  final List<TileMark> marks;
  final TileMark mode;

  /// Blanks still available to mark on this turn (2 minus blanks used in
  /// other turns minus blanks already marked here).
  final int blanksLeft;
  final ValueChanged<TileMark> onModeChanged;
  final ValueChanged<int> onToggle;

  bool _canToggle(int index) {
    final current = marks[index];
    if (current == mode) {
      return true;
    }
    return mode != TileMark.blank || blanksLeft > 0;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final blankModeDisabled =
        blanksLeft <= 0 && !marks.contains(TileMark.blank);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tap a letter to mark it',
                style: textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ),
            _ModeChip(
              label: 'Blank',
              selected: mode == TileMark.blank,
              onTap: () => onModeChanged(TileMark.blank),
            ),
            const SizedBox(width: 6),
            _ModeChip(
              label: 'On board',
              selected: mode == TileMark.onBoard,
              onTap: () => onModeChanged(TileMark.onBoard),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final hitWidth = letterHitWidth(
              letters: word.length,
              maxWidth: constraints.maxWidth,
            );
            return Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < word.length; i++)
                  _LetterTile(
                    letter: word[i],
                    mark: marks[i],
                    enabled: _canToggle(i),
                    hitWidth: hitWidth,
                    onTap: () => onToggle(i),
                  ),
              ],
            );
          },
        ),
        if (mode == TileMark.blank && blankModeDisabled) ...[
          const SizedBox(height: 6),
          Text(
            'Both blanks are already on the board.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: colors.faint),
          ),
        ],
      ],
    );
  }
}

/// Narrowest letter hit box: a 34 px tile plus a 4 px gap, so a 15-letter
/// word still fits two rows on a 360 px phone.
const double _compactLetterHitWidth = 38;

/// Width of each letter's hit box. Boxes sit edge to edge (no dead gaps) and
/// are as wide as the rows allow, up to [AppSpacing.minTouchTarget]: short
/// words get full 44 px targets, long words keep the same number of rows they
/// would need at the compact width.
@visibleForTesting
double letterHitWidth({required int letters, required double maxWidth}) {
  if (letters <= 0 || !maxWidth.isFinite) {
    return AppSpacing.minTouchTarget;
  }
  final perRow = math.max(1, (maxWidth / _compactLetterHitWidth).floor());
  final rows = (letters / perRow).ceil();
  final balancedPerRow = (letters / rows).ceil();
  return math.min(
    AppSpacing.minTouchTarget,
    math.max(_compactLetterHitWidth, maxWidth / balancedPerRow),
  );
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.accentSoft : colors.field,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? colors.accent : colors.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({
    required this.letter,
    required this.mark,
    required this.enabled,
    required this.hitWidth,
    required this.onTap,
  });

  final String letter;
  final TileMark mark;
  final bool enabled;

  /// Width of the tappable box; the drawn tile sits centred inside it.
  final double hitWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (background, border, ink, value, caption) = switch (mark) {
      TileMark.placed => (
        colors.card,
        colors.line,
        colors.ink,
        '${TileSet.values[letter] ?? 0}',
        'tile',
      ),
      TileMark.blank => (
        colors.accentSoft,
        colors.accent,
        colors.accent,
        '0',
        'blank',
      ),
      TileMark.onBoard => (
        colors.field,
        colors.field,
        colors.faint,
        '',
        'already on board',
      ),
    };
    // The whole hit box is tappable, not just the drawn tile, so a slightly
    // missed tap still lands.
    final tileWidth = (hitWidth - 6).clamp(34.0, 38.0);
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$letter, $caption',
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: hitWidth,
          height: AppSpacing.minTouchTarget,
          child: Center(
            child: Material(
              color: background,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: enabled ? onTap : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: tileWidth,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: border,
                      width: mark == TileMark.blank ? 1.5 : 1,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Center(
                        child: Text(
                          letter,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 3,
                        bottom: 2,
                        child: Text(
                          value,
                          style: TextStyle(fontSize: 9, height: 1, color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// History/word display: blank letters in accent + underline, letters that
/// were already on the board faded.
List<TextSpan> markedWordSpans(
  BuildContext context, {
  required String word,
  required String? tileMarks,
}) {
  final colors = context.appColors;
  final marks = TileMarks.decode(tileMarks, word.length);
  return [
    for (var i = 0; i < word.length; i++)
      TextSpan(
        text: word[i],
        style: switch (marks[i]) {
          TileMark.placed => null,
          TileMark.blank => TextStyle(
            color: colors.accent,
            decoration: TextDecoration.underline,
            decorationColor: colors.accent,
          ),
          TileMark.onBoard => TextStyle(color: colors.faint),
        },
      ),
  ];
}
