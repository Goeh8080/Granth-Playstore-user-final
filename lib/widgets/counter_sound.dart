import 'dart:async';
import '../util/io.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'naam_counter.dart';

/// Pre-loaded, low-latency wooden tap click for the Counter button.
///
/// Uses an [AudioPool] on both Android and Web so rapid taps have no start-up
/// lag and can overlap cleanly without ducking background audio. No-ops under
/// `flutter test` unless [debugPlay] is set. Honours the persisted speaker
/// toggle ([NaamCounter.soundOn], default on).
class CounterSound {
  CounterSound._();
  static final CounterSound I = CounterSound._();

  static const assetPath = 'brand/counter/click.wav';

  /// Tests: called instead of the real player when set.
  @visibleForTesting
  static void Function()? debugPlay;

  AudioPool? _pool;
  Future<void>? _loading;

  static bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Warm the pool as soon as the Counter page is on screen.
  Future<void> ensureLoaded() async {
    if (_inTest) return;
    _loading ??= _open();
    try {
      await _loading;
    } catch (_) {
      _loading = null;
    }
  }

  Future<void> _open() async {
    final ctx = kIsWeb
        ? null
        : AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: false,
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.assistanceSonification,
              audioFocus: AndroidAudioFocus.none,
            ),
          );
    _pool = await AudioPool.create(
      source: AssetSource(assetPath),
      maxPlayers: 4,
      minPlayers: 1,
      playerMode: kIsWeb ? PlayerMode.mediaPlayer : PlayerMode.lowLatency,
      audioContext: ctx,
    );
  }

  /// Play one crisp tap tick if sound is on. Never throws, never blocks the count.
  void play() {
    try {
      if (!NaamCounter.I.soundOn) return;
      if (debugPlay != null) {
        debugPlay!();
        return;
      }
      if (_inTest) return;
      unawaited(_playLive());
    } catch (_) {}
  }

  Future<void> _playLive() async {
    try {
      await ensureLoaded();
      await _pool?.start(volume: 1.0);
    } catch (_) {
      // Fallback: recreate pool once if the underlying player was released.
      _pool = null;
      _loading = null;
    }
  }
}
