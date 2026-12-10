import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_notifier.dart';

final hapticsServiceProvider = Provider<HapticsService>((ref) {
  return HapticsService(
    isEnabled: () => ref.read(settingsProvider).hapticsEnabled,
  );
});

/// Thin wrapper so features stay free of direct [HapticFeedback] calls.
class HapticsService {
  // ignore: prefer_initializing_formals
  HapticsService({required bool Function() isEnabled}) : _isEnabled = isEnabled;

  final bool Function() _isEnabled;

  Future<void> light() async {
    if (!_isEnabled()) {
      return;
    }
    await HapticFeedback.lightImpact();
  }

  Future<void> medium() async {
    if (!_isEnabled()) {
      return;
    }
    await HapticFeedback.mediumImpact();
    await _androidBoost();
  }

  Future<void> heavy() async {
    if (!_isEnabled()) {
      return;
    }
    await HapticFeedback.heavyImpact();
    await _androidBoost();
  }

  /// Strong double pulse when the turn clock expires (no screen flash).
  Future<void> expiryPulse({
    Duration gap = const Duration(milliseconds: 280),
  }) async {
    if (!_isEnabled()) {
      return;
    }
    await HapticFeedback.heavyImpact();
    await _androidBoost();
    await Future<void>.delayed(gap);
    if (!_isEnabled()) {
      return;
    }
    await HapticFeedback.heavyImpact();
    await _androidBoost();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!_isEnabled()) {
      return;
    }
    // A third beat: a buzz on Android, a last tap on iPhone.
    if (_isAndroid) {
      await HapticFeedback.vibrate();
    } else {
      await HapticFeedback.heavyImpact();
    }
  }

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Many Android phones barely feel impact haptics, so a short vibration
  /// backs them up. iPhone impacts are already crisp, and vibrate() there is
  /// a long system buzz, so iOS gets the impact alone.
  Future<void> _androidBoost() async {
    if (_isAndroid) {
      await HapticFeedback.vibrate();
    }
  }

  Future<void> selection() async {
    if (!_isEnabled()) {
      return;
    }
    // Using mediumImpact for tactile "click" across all devices.
    await HapticFeedback.mediumImpact();
  }
}
