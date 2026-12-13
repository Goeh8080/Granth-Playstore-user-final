import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../state/ui_prefs.dart';

/// CP9 (Goutam, light sign-in page): a watercolour wash with real-looking, shiny sun rays —
/// tapered rays with gaps between them that turn slowly, behind the [LoginMandala]. Still
/// with reduced motion. The painted lotus was replaced by the exact mandala (CP9v2).
class SunPetalBackground extends StatefulWidget {
  const SunPetalBackground({super.key, required this.center, this.radius = 150});

  /// Where the sun / lotus sits, as a fraction of the box (0..1).
  final Offset center;
  final double radius;
  @override
  State<SunPetalBackground> createState() => _SunPetalBackgroundState();
}

class _SunPetalBackgroundState extends State<SunPetalBackground> with SingleTickerProviderStateMixin {
  // one full turn of the rays every 60 s; petals 40 s / 28 s
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 120));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = !kIsWeb && UiPrefs.I.animations && !MediaQuery.disableAnimationsOf(context);
    if (on) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              key: const ValueKey('login-sun-rays'),
              painter: _RaysPainter(widget.center, _c.value * 2 * math.pi * 2, widget.radius),
            ),
          ),
        ]),
      );
}

/// Soft paper with a few watercolour blooms (radial washes with darker, uneven edges).
class _WashPainter extends CustomPainter {
  const _WashPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF7EA), Color(0xFFFFEBD2), Color(0xFFFDF3E6)]).createShader(r));
    void bloom(double x, double y, double rad, Color c) {
      final o = Offset(s.width * x, s.height * y);
      final rr = s.shortestSide * rad;
      // body + a slightly stronger rim, as pigment gathers at the edge of a wash
      canvas.drawCircle(o, rr, Paint()..shader = RadialGradient(colors: [c.withValues(alpha: c.a * 0.55), c.withValues(alpha: c.a * 0.8), c.withValues(alpha: 0)], stops: const [0, 0.82, 1]).createShader(Rect.fromCircle(center: o, radius: rr)));
    }

    bloom(0.08, 0.10, 0.55, const Color(0x55F7B267));
    bloom(0.95, 0.18, 0.50, const Color(0x40E86A6A));
    bloom(0.15, 0.62, 0.60, const Color(0x38F4C57A));
    bloom(0.90, 0.70, 0.55, const Color(0x30C9A0DC));
    bloom(0.50, 0.95, 0.70, const Color(0x40FFC58A));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// 24 tapered rays with gaps, alternating long / short, each a white→gold→clear gradient
/// (the shine), plus a soft glow at the centre.
class _RaysPainter extends CustomPainter {
  _RaysPainter(this.c, this.turn, this.radius);
  final Offset c;
  final double turn;
  final double radius;
  @override
  void paint(Canvas canvas, Size s) {
    final o = Offset(s.width * c.dx, s.height * c.dy);
    final far = s.longestSide * 0.95;
    canvas.drawCircle(o, radius * 2.2, Paint()..shader = RadialGradient(colors: const [Color(0xCCFFF6D8), Color(0x66FFD98A), Color(0x00FFD98A)], stops: const [0, 0.45, 1]).createShader(Rect.fromCircle(center: o, radius: radius * 2.2)));
    const n = 24;
    for (var i = 0; i < n; i++) {
      final a = turn / 2 + i * 2 * math.pi / n;
      final long = i.isEven;
      final len = long ? far : far * 0.62;
      final half = (long ? 0.050 : 0.034); // angular half-width: leaves a clear gap between rays
      final inner = radius * 0.55;
      final p = Path()
        ..moveTo(o.dx + math.cos(a - half * 0.35) * inner, o.dy + math.sin(a - half * 0.35) * inner)
        ..lineTo(o.dx + math.cos(a - half) * len, o.dy + math.sin(a - half) * len)
        ..lineTo(o.dx + math.cos(a + half) * len, o.dy + math.sin(a + half) * len)
        ..lineTo(o.dx + math.cos(a + half * 0.35) * inner, o.dy + math.sin(a + half * 0.35) * inner)
        ..close();
      final shader = RadialGradient(
        colors: long ? const [Color(0xF2FFFFFF), Color(0xB3FFD36B), Color(0x40F0A83C), Color(0x00F0A83C)] : const [Color(0xCCFFFFFF), Color(0x80FFE29A), Color(0x00FFE29A)],
        stops: long ? const [0.0, 0.25, 0.6, 1.0] : const [0.0, 0.35, 1.0],
      ).createShader(Rect.fromCircle(center: o, radius: len));
      canvas.drawPath(p, Paint()..shader = shader);
      // a thin bright core line on the long rays = the "shiny" glint
      if (long) {
        canvas.drawLine(
          Offset(o.dx + math.cos(a) * inner, o.dy + math.sin(a) * inner),
          Offset(o.dx + math.cos(a) * len * 0.55, o.dy + math.sin(a) * len * 0.55),
          Paint()
            ..strokeWidth = 1.4
            ..shader = RadialGradient(colors: const [Color(0xE6FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCircle(center: o, radius: len * 0.55)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter old) => old.turn != turn || old.c != c;
}

/// The watercolour paper of the sign-in page (full screen, still).
class WatercolourWash extends StatelessWidget {
  const WatercolourWash({super.key});
  @override
  Widget build(BuildContext context) => const RepaintBoundary(child: CustomPaint(key: ValueKey('login-wash'), painter: _WashPainter(), child: SizedBox.expand()));
}

/// Soft peach watercolour spray on the sign-in bottom sheet, blending into the page wash.
class SheetPeachWash extends StatelessWidget {
  const SheetPeachWash({super.key});
  @override
  Widget build(BuildContext context) => const RepaintBoundary(child: CustomPaint(key: ValueKey('login-sheet-wash'), painter: _SheetPeachPainter(), child: SizedBox.expand()));
}

class _SheetPeachPainter extends CustomPainter {
  const _SheetPeachPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    // Graduates from the page's warm peach into a light cream so the sheet is not a hard white box.
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF1E0), Color(0xFFFFE6C8), Color(0xFFFFF6EA)]).createShader(r));
    void bloom(double x, double y, double rad, Color c) {
      final o = Offset(s.width * x, s.height * y);
      final rr = s.shortestSide * rad;
      canvas.drawCircle(o, rr, Paint()..shader = RadialGradient(colors: [c.withValues(alpha: c.a * 0.7), c.withValues(alpha: c.a * 0.35), c.withValues(alpha: 0)], stops: const [0, 0.62, 1]).createShader(Rect.fromCircle(center: o, radius: rr)));
    }
    bloom(0.12, 0.18, 0.85, const Color(0x55FFC58A));
    bloom(0.88, 0.08, 0.70, const Color(0x40F4B184));
    bloom(0.55, 0.95, 0.90, const Color(0x38FFD2A8));
    bloom(0.05, 0.75, 0.55, const Color(0x28E8A87C));
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
