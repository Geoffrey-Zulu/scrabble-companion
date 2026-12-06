import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

import 'package:scrabble_companion/core/services/sound_service.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';

/// Records the player calls [JustAudioSoundService] makes.
class FakeAudioPlayer implements AudioPlayer {
  final calls = <String>[];
  bool isPlaying = true;

  @override
  bool get playing => isPlaying;

  @override
  Future<void> pause() async {
    calls.add('pause');
    isPlaying = false;
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    calls.add('seek $position');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    isPlaying = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('JustAudioSoundService.stop', () {
    test('pauses and rewinds instead of releasing the player', () async {
      final player = FakeAudioPlayer();
      final service = JustAudioSoundService(player: player);

      await service.stop();

      expect(player.calls, ['pause', 'seek ${Duration.zero}']);
      expect(player.playing, isFalse);
    });

    test('still rewinds when nothing is playing', () async {
      final player = FakeAudioPlayer()..isPlaying = false;
      final service = JustAudioSoundService(player: player);

      await service.stop();

      expect(player.calls, isNot(contains('stop')));
      expect(player.calls, contains('seek ${Duration.zero}'));
    });
  });

  test('sound service survives unrelated settings changes', () {
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(SettingsNotifier.new)],
    );
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier)
      ..hydrate(const AppSettings(soundMode: TimerSoundMode.off));

    final before = container.read(soundServiceProvider);
    expect(before, isA<SilentSoundService>());

    settings
      ..setHapticsEnabled(enabled: false)
      ..setThemeMode(AppThemeMode.dark)
      // Saved by older versions; no longer settable in the app.
      ..hydrate(
        container
            .read(settingsProvider)
            .copyWith(warnAtSeconds: 20, soundVolume: 0.5),
      );

    expect(identical(container.read(soundServiceProvider), before), isTrue);
  });
}
