import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/tile_set.dart';
import '../../../core/design/design.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/widgets/sc_bottom_sheet.dart';
import '../../../core/widgets/sc_buttons.dart';
import '../domain/game_models.dart';
import '../domain/tiles.dart';

/// Asks who went out and what was left on each rack. Returns the settlement
/// to apply (empty when the user skips), or null if the sheet was dismissed.
Future<EndGameSettlement?> showEndGameSheet(
  BuildContext context, {
  required List<GamePlayer> players,
}) {
  return showScBottomSheet<EndGameSettlement>(
    context: context,
    builder: (context) => _EndGameSheet(players: players),
  );
}

class _EndGameSheet extends ConsumerStatefulWidget {
  const _EndGameSheet({required this.players});

  final List<GamePlayer> players;

  @override
  ConsumerState<_EndGameSheet> createState() => _EndGameSheetState();
}

class _EndGameSheetState extends ConsumerState<_EndGameSheet> {
  int? _wentOut;
  late final Map<int, TextEditingController> _racks = {
    for (final p in widget.players)
      p.seatIndex: TextEditingController()..addListener(_refresh),
  };

  @override
  void dispose() {
    for (final controller in _racks.values) {
      controller
        ..removeListener(_refresh)
        ..dispose();
    }
    super.dispose();
  }

  void _refresh() => setState(() {});

  EndGameSettlement get _settlement => EndGameSettlement(
    wentOutSeat: _wentOut,
    racks: {
      for (final p in widget.players)
        if (p.seatIndex != _wentOut)
          p.seatIndex: EndGameSettlement.cleanRack(_racks[p.seatIndex]!.text),
    },
  );

  void _selectWentOut(int? seat) {
    ref.read(hapticsServiceProvider).selection();
    setState(() => _wentOut = seat);
  }

  void _finish({required bool skip}) {
    FocusManager.instance.primaryFocus?.unfocus();
    ref.read(hapticsServiceProvider).medium();
    Navigator.of(context).pop(
      skip
          ? const EndGameSettlement(wentOutSeat: null, racks: {})
          : _settlement,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final adjustments = _settlement.adjustments;
    final bonus = _wentOut == null ? 0 : (adjustments[_wentOut] ?? 0);

    return ScBottomSheetBody(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Finish game', style: textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Each player loses the value of the tiles left on their rack. '
            'Whoever went out gains that total.',
            style: textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'WHO WENT OUT?',
                    style: textTheme.labelMedium?.copyWith(color: colors.faint),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in widget.players)
                        _Choice(
                          label: p.name,
                          selected: _wentOut == p.seatIndex,
                          onTap: () => _selectWentOut(p.seatIndex),
                        ),
                      _Choice(
                        label: 'No one',
                        selected: _wentOut == null,
                        onTap: () => _selectWentOut(null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'TILES LEFT ON RACKS',
                    style: textTheme.labelMedium?.copyWith(color: colors.faint),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Type the letters, ? for a blank.',
                    style: textTheme.bodySmall?.copyWith(color: colors.faint),
                  ),
                  const SizedBox(height: 8),
                  for (final p in widget.players)
                    if (p.seatIndex != _wentOut)
                      _RackRow(
                        name: p.name,
                        controller: _racks[p.seatIndex]!,
                        delta: adjustments[p.seatIndex] ?? 0,
                      )
                    else
                      _BonusRow(name: p.name, bonus: bonus),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ScPrimaryButton(
            label: 'Finish game',
            expanded: true,
            onPressed: () => _finish(skip: false),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => _finish(skip: true),
            child: const Text('Skip, finish without changes'),
          ),
        ],
      ),
    );
  }
}

class _RackRow extends StatelessWidget {
  const _RackRow({
    required this.name,
    required this.controller,
    required this.delta,
  });

  final String name;
  final TextEditingController controller;
  final int delta;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z?]')),
                LengthLimitingTextInputFormatter(TileSet.rackSize),
                _UpperCase(),
              ],
              decoration: InputDecoration(
                hintText: 'e.g. QE?',
                isDense: true,
                filled: true,
                fillColor: colors.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            child: Text(
              delta == 0 ? '0' : '$delta',
              textAlign: TextAlign.end,
              style: textTheme.titleMedium?.copyWith(
                color: delta < 0 ? colors.invalid : colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BonusRow extends StatelessWidget {
  const _BonusRow({required this.name, required this.bonus});

  final String name;
  final int bonus;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.accentSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$name went out',
                style: textTheme.titleSmall?.copyWith(color: colors.accent),
              ),
            ),
            Text(
              '+$bonus',
              style: textTheme.titleMedium?.copyWith(
                color: colors.accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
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
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected ? colors.accent : colors.ink,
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

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
