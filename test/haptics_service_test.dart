import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/services/haptics_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method.startsWith('HapticFeedback')) {
            calls.add(
              call.arguments == null
                  ? call.method
                  : '${call.method}:${call.arguments}',
            );
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    debugDefaultTargetPlatformOverride = null;
  });

  const impactMedium = 'HapticFeedback.vibrate:HapticFeedbackType.mediumImpact';
  const impactHeavy = 'HapticFeedback.vibrate:HapticFeedbackType.heavyImpact';
  const buzz = 'HapticFeedback.vibrate';

  test('Android backs impacts up with a vibration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final haptics = HapticsService(isEnabled: () => true);
    await haptics.medium();
    await haptics.heavy();
    expect(calls, [impactMedium, buzz, impactHeavy, buzz]);
  });

  test('iPhone gets the impact alone, never the long system buzz', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final haptics = HapticsService(isEnabled: () => true);
    await haptics.medium();
    await haptics.heavy();
    await haptics.expiryPulse(gap: Duration.zero);
    expect(calls, isNot(contains(buzz)));
    expect(calls, [
      impactMedium,
      impactHeavy,
      impactHeavy,
      impactHeavy,
      impactHeavy,
    ]);
  });

  test('nothing fires when haptics are off', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final haptics = HapticsService(isEnabled: () => false);
    await haptics.medium();
    await haptics.expiryPulse(gap: Duration.zero);
    expect(calls, isEmpty);
  });
}
