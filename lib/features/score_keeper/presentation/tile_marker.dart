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

    // Swallow near-miss taps: the sheet closes on taps in empty space, and
    // losing a half-entered turn to a slightly missed tile is painful.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Column(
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < word.length; i++)
                _LetterTile(
                  letter: word[i],
                  mark: marks[i],
                  enabled: _canToggle(i),
                  onTap: () => onToggle(i),
                ),
            ],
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
      ),
    );
  }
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
            constraints: const BoxConstraints(minHeight: 32),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({
    required this.letter,
    required this.mark,
    required this.enabled,
    required this.onTap,
  });

  final String letter;
  final TileMark mark;
  final bool enabled;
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
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$letter, $caption',
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          // Disabled tiles still absorb the tap (see TileMarker).
          onTap: enabled ? onTap : () {},
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 34,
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
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
                Positioned(
                  right: 3,
                  bottom: 1,
                  child: Text(value, style: TextStyle(fontSize: 9, color: ink)),
                ),
              ],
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
