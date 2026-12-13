import 'dart:async';
import '../util/io.dart' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../state/motion.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// "ग्रंथ प्रबंधन" under the logo on the opening screen (round 8: bigger, was 34).
const double kSplashTitleSize = 44;

/// CP2: the in-app intro clip (Sant Rampal Ji Maharaj app opening, light peach watercolour
/// background, 4-way sun rays). 720×1600 H.264, exactly 4 s. Played by `video_player`
/// (already a dependency) — the native launcher splash / icon are not changed.
const String kSplashIntroVideo = 'assets/brand/video/splash_intro.mp4';

/// First frame of [kSplashIntroVideo]: shown at once (and alone if the clip cannot play).
const String kSplashIntroPoster = 'assets/brand/splash_intro_poster.jpg';

/// Peach edge colour of the intro clip (behind the poster while it decodes).
const Color kSplashIntroBg = Color(0xFFF8C592);

final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Animated opening: the native white splash hands over to this — the mala beads string
/// themselves around the logo, a saffron glow blooms, the title rises, then the whole
/// card zooms out to reveal the app (the original only showed a static splash for 2.6 s).
class AnimatedSplash extends StatefulWidget {
  const AnimatedSplash({
    super.key,
    required this.child,
    this.ready,
    this.duration = const Duration(milliseconds: 1900),
    this.maxWait = const Duration(milliseconds: 2600),
    this.hardLimit = const Duration(milliseconds: 3500),
    this.video,
    this.poster,
  });
  final Widget child;

  /// CP2: a full-screen (cover) intro clip played once instead of the mala logo card; the
  /// [duration] should match its length. Tap anywhere to skip. Null = the mala card.
  final String? video;

  /// Still shown under [video] until its first frame (and if it fails to play).
  final String? poster;

  /// Optional work the splash may wait for, but only until [maxWait] after start.
  final Future<void>? ready;
  final Duration duration;

  /// Latest moment the zoom-out starts, whatever [ready] is doing (network, cache…).
  final Duration maxWait;

  /// Fail-safe: the app is shown at this point even if an animation never completes.
  final Duration hardLimit;

  /// Present only while the opening overlay is on screen (used by tests).
  static const overlayKey = ValueKey('splash-overlay');
  @override
  State<AnimatedSplash> createState() => _AnimatedSplashState();
}

class _AnimatedSplashState extends State<AnimatedSplash> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: widget.duration);
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _done = false;

  /// Keeps the app under the splash alive when the splash leaves. Without it the tree
  /// shape changed (Stack → child) and the whole home screen was built again: the
  /// header counters counted up from 0 a second time and early state was lost.
  final GlobalKey _appKey = GlobalKey(debugLabel: 'app-under-splash');
  Timer? _failSafe;
  Timer? _gateTimer;

  /// Completes [AnimatedSplash.maxWait] after start, or as soon as the splash finishes.
  final Completer<void> _gate = Completer<void>();

  VideoPlayerController? _video;
  bool _videoReady = false;

  /// Completes when the clip is ready to play, failed, or took too long (the intro timer
  /// starts then, so the clip is not cut short by its own load time).
  final Completer<void> _videoGate = Completer<void>();

  /// Intro-clip skip: present only while the clip intro is on screen (tests).
  static const skipKey = ValueKey('splash-intro');

  @override
  void initState() {
    super.initState();
    _failSafe = Timer(widget.hardLimit, _finish);
    _gateTimer = Timer(widget.maxWait, _openGate);
    _loadVideo();
    _run();
  }

  Future<void> _loadVideo() async {
    final src = widget.video;
    if (src == null || _inTest) {
      _videoGate.complete();
      return;
    }
    final c = VideoPlayerController.asset(src, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _video = c;
    Timer(const Duration(milliseconds: 900), () {
      if (!_videoGate.isCompleted) _videoGate.complete();
    });
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(false);
      if (!mounted || _done) return;
      await c.play();
      if (mounted) setState(() => _videoReady = true);
    } catch (_) {
      // The poster stays; the timing below still hands over to the app.
    }
    if (!_videoGate.isCompleted) _videoGate.complete();
  }

  /// Tap on the intro clip: go to the app now.
  void _skip() {
    if (_done || _out.isAnimating || _out.value > 0) return;
    _intro.stop();
    _gateTimer?.cancel();
    _openGate();
    _out.forward().orCancel.catchError((Object _) {}).whenComplete(_finish);
  }

  void _openGate() {
    if (!_gate.isCompleted) _gate.complete();
  }

  void _finish() {
    _failSafe?.cancel();
    _gateTimer?.cancel();
    _openGate();
    if (mounted && !_done) setState(() => _done = true);
    final v = _video;
    _video = null;
    v?.dispose();
  }

  /// Completes with [f] or with the gate, whichever is first; never throws.
  Future<void> _orGate(Future<void> f) => Future.any<void>([f.catchError((Object _) {}), _gate.future]);

  Future<void> _run() async {
    try {
      // Intro (1.9 s; the clip's length with [AnimatedSplash.video]) → wait for [ready]
      // only until maxWait → zoom out (0.52 s).
      if (widget.video != null) await _videoGate.future;
      if (!mounted || _done || _out.value > 0) return;
      await _orGate(_intro.forward().orCancel);
      await _orGate(widget.ready ?? Future<void>.value());
      if (!mounted || _done) return;
      _gateTimer?.cancel();
      await _out.forward().orCancel.catchError((Object _) {});
    } catch (_) {
      // Never let the opening animation block the app.
    }
    _finish();
  }

  @override
  void dispose() {
    _failSafe?.cancel();
    _gateTimer?.cancel();
    _intro.dispose();
    _out.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = KeyedSubtree(key: _appKey, child: widget.child);
    if (_done) return app;
    return Stack(key: AnimatedSplash.overlayKey, fit: StackFit.expand, children: [
      // The app underneath scales up into place as the splash leaves.
      AnimatedBuilder(
        animation: _out,
        child: app,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(_out.value);
          // Round 8: the app also comes into focus (blur 10 → 0) while it fades in. Dropped at
          // the end of the zoom-out (t == 1) and with "एनिमेशन: कम" / the phone's no-animation.
          final blur = Motion.on(context) ? 10 * (1 - t) : 0.0;
          final scaled = Transform.scale(scale: 0.94 + 0.06 * t, child: child);
          return Opacity(
            opacity: t,
            child: blur < 0.05 ? scaled : ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: ui.TileMode.decal), child: scaled),
          );
        },
      ),
      if (widget.video != null) _clip() else AnimatedBuilder(
        animation: Listenable.merge([_intro, _out]),
        builder: (context, _) {
          final v = _intro.value;
          final o = Curves.easeInCubic.transform(_out.value);
          final beads = Curves.easeInOut.transform((v / 0.6).clamp(0, 1));
          final pop = Curves.elasticOut.transform(((v - 0.05) / 0.5).clamp(0, 1));
          final glow = Curves.easeOut.transform(((v - 0.45) / 0.4).clamp(0, 1));
          final title = Curves.easeOutCubic.transform(((v - 0.55) / 0.4).clamp(0, 1));
          return IgnorePointer(
            ignoring: _out.value > 0.3,
            child: Opacity(
              opacity: 1 - o,
              child: Container(
                color: Colors.white,
                alignment: Alignment.center,
                child: Transform.scale(
                  scale: 1 + 0.35 * o,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(36),
                        boxShadow: [BoxShadow(color: GColors.saffron.withValues(alpha: 0.45 * glow), blurRadius: 48 * glow, spreadRadius: 6 * glow)],
                      ),
                      child: Transform.scale(scale: 0.6 + 0.4 * pop, child: MalaShine(size: 144, shineKey: 'splash-logo-shine', child: LogoIcon(size: 144, progress: beads))),
                    ),
                    const SizedBox(height: 28),
                    Opacity(
                      opacity: title,
                      child: Transform.translate(
                        offset: Offset(0, 16 * (1 - title)),
                        child: Text('ग्रंथ प्रबंधन', style: GText.display(size: kSplashTitleSize, color: GColors.maroon, letterSpacing: 0.5)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    ]);
  }

  /// CP2 intro: the clip full screen (cover), poster underneath; tap to skip; zooms/fades out
  /// like the mala card.
  Widget _clip() {
    final c = _video;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: AnimatedBuilder(
        animation: _out,
        builder: (context, child) {
          final o = Curves.easeInCubic.transform(_out.value);
          return IgnorePointer(
            ignoring: _out.value > 0.3,
            child: Opacity(opacity: 1 - o, child: Transform.scale(scale: 1 + 0.12 * o, child: child)),
          );
        },
        child: GestureDetector(
          key: skipKey,
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: ColoredBox(
            color: kSplashIntroBg,
            child: Stack(fit: StackFit.expand, children: [
              if (widget.poster != null) Image.asset(widget.poster!, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              if (c != null && _videoReady)
                FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
