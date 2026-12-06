import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import 'toast_controller.dart';

/// Floating toast above the bottom navigation. Only a toast with an action
/// takes touches; everything else passes through to the page below.
class ScToastHost extends ConsumerWidget {
  const ScToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<ToastMessage?>(toastProvider, (previous, next) {
      if (next == null || next.id == previous?.id) {
        return;
      }
      // Screen readers don't notice text that just appears; say it.
      final action = next.action;
      SemanticsService.sendAnnouncement(
        View.of(context),
        action == null ? next.text : '${next.text}. ${action.label} available',
        Directionality.of(context),
      );
    });

    final toast = ref.watch(toastProvider);
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final bottom =
        MediaQuery.paddingOf(context).bottom + AppSpacing.navHeight + 20;

    Widget? body;
    if (toast != null) {
      final action = toast.action;
      body = Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.pageX,
          0,
          AppSpacing.pageX,
          bottom,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.ink,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 11, action == null ? 20 : 6, 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    toast.text,
                    style: textTheme.labelLarge?.copyWith(color: colors.bg),
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () =>
                        ref.read(toastProvider.notifier).runAction(),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.accent,
                      minimumSize: const Size(48, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(action.label),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      if (action == null) {
        body = IgnorePointer(child: body);
      }
    }

    return AnimatedSwitcher(
      duration: AppMotion.fadeUp,
      switchInCurve: AppMotion.standard,
      child: body == null
          ? const SizedBox.shrink()
          : Align(
              key: ValueKey(toast!.id),
              alignment: Alignment.bottomCenter,
              child: body,
            ),
    );
  }
}
