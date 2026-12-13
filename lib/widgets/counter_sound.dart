import 'dart:async';
import '../util/io.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'naam_counter.dart';

/// Pre-loaded, low-latency click/bell for the Counter button.
///
/// A small [AudioPool] keeps players warm so rapid taps have no start-up lag
/// and can overlap slightly. No-ops under `flutter test` unless [debugPlay]
/// is set. Honours the persisted speaker toggle ([NaamCounter.soundOn],
/// default on).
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
    if (_inTest || kIsWeb) return;
    _loading ??= _open();
    try {
      await _loading;
    } catch (_) {
      _loading = null;
    }
  }

  Future<void> _open() async {
    _pool = await AudioPool.create(
      source: AssetSource(assetPath),
      maxPlayers: 4,
      minPlayers: 1,
      playerMode: PlayerMode.lowLatency,
    );
  }

  /// Play one tick if sound is on. Never throws, never blocks the count.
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
      await _pool?.start(volume: 0.6);
    } catch (_) {}
  }
}
