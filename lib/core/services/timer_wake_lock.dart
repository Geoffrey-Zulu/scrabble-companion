import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Whether a feature currently needs the screen kept on.
///
/// Features write it (the turn timer holds it while its clock runs), so core
/// never has to import a feature to decide when to keep the screen awake.
final keepScreenOnProvider = NotifierProvider<KeepScreenOnController, bool>(
  KeepScreenOnController.new,
);

class KeepScreenOnController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Keep the screen on until [release] is called.
  void hold() => state = true;

  /// Let the screen sleep again.
  void release() => state = false;
}

/// Applies [keepScreenOnProvider] to the platform wake lock. The app root
/// watches this for the app's lifetime. (The name dates from when it read the
/// timer directly; it no longer depends on any feature.)
final timerWakeLockProvider = Provider<void>((ref) {
  ref
    ..listen<bool>(keepScreenOnProvider, (previous, next) {
      final wasLocked = previous ?? false;
      if (next == wasLocked) {
        return;
      }
      if (next) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    })
    ..onDispose(WakelockPlus.disable);
});
