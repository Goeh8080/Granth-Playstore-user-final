import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/ui_prefs.dart';

/// CP9 (Goutam, light sign-in page): a watercolour wash with real-looking, shiny sun rays —
/// tapered rays with gaps between them that turn slowly — and two layers of lotus petals
/// around the logo: the BACK layer turns right (clockwise), the FRONT layer turns left, in
/// an endless loop. Still with reduced motion.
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
    final on = UiPrefs.I.animations && !MediaQuery.disableAnimationsOf(context);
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
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              key: const ValueKey('login-petals'),
              painter: _PetalsPainter(widget.center, widget.radius, back: _c.value * 2 * math.pi * 3, front: -_c.value * 2 * math.pi * 4.3),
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

/// Two rings of lotus petals: back (16 big petals, saffron/rose) and front (12 smaller
/// petals, cream/gold), each petal a soft watercolour gradient with a darker tip vein.
class _PetalsPainter extends CustomPainter {
  _PetalsPainter(this.c, this.radius, {required this.back, required this.front});
  final Offset c;
  final double radius;
  final double back;
  final double front;

  void _ring(Canvas canvas, Offset o, int n, double len, double width, double rot, List<Color> colors, Color vein) {
    for (var i = 0; i < n; i++) {
      final a = rot + i * 2 * math.pi / n;
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(a);
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(width, -len * 0.25, width * 0.9, -len * 0.8, 0, -len)
        ..cubicTo(-width * 0.9, -len * 0.8, -width, -len * 0.25, 0, 0)
        ..close();
      final rect = Rect.fromLTWH(-width, -len, width * 2, len);
      canvas.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: colors).createShader(rect));
      canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = vein.withValues(alpha: 0.35));
      canvas.drawLine(Offset(0, -len * 0.25), Offset(0, -len * 0.85), Paint()
        ..strokeWidth = 0.8
        ..color = vein.withValues(alpha: 0.3));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final o = Offset(s.width * c.dx, s.height * c.dy);
    _ring(canvas, o, 16, radius * 1.18, radius * 0.24, back, const [Color(0x00F7A15A), Color(0xB3F49A5C), Color(0xE6E2566B)], const Color(0xFF9B2C3E));
    _ring(canvas, o, 12, radius * 0.92, radius * 0.25, front, const [Color(0x00FFE7B0), Color(0xD9FFE0A3), Color(0xF2F6B54C)], const Color(0xFFB0741F));
    canvas.drawCircle(o, radius * 0.62, Paint()..shader = RadialGradient(colors: const [Color(0xFFFFFFFF), Color(0xF2FFF8EC), Color(0x00FFF8EC)], stops: const [0, 0.78, 1]).createShader(Rect.fromCircle(center: o, radius: radius * 0.62)));
  }

  @override
  bool shouldRepaint(covariant _PetalsPainter old) => old.back != back || old.front != front || old.c != c;
}

/// The watercolour paper of the sign-in page (full screen, still).
class WatercolourWash extends StatelessWidget {
  const WatercolourWash({super.key});
  @override
  Widget build(BuildContext context) => const RepaintBoundary(child: CustomPaint(key: ValueKey('login-wash'), painter: _WashPainter(), child: SizedBox.expand()));
}
