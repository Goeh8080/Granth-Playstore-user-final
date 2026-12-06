import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Translucent Liquid Glass chip (Apple HIG / WWDC25): blurred backdrop, a
/// specular top-left edge, a soft inner glow and a rounded capsule. Used for
/// the mast header buttons. Lightweight — no extra packages.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.radius,
    this.onDark = true,
  });

  final Widget child;
  final double? width;
  final double? height;
  final double? radius;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius ?? 999);
    final fillTop = onDark ? const Color(0x59FFFFFF) : const Color(0x99FFFFFF);
    final fillMid = onDark ? const Color(0x14FFFFFF) : const Color(0x55FFFFFF);
    final fillBot = onDark ? const Color(0x33FFFFFF) : const Color(0x73FFFFFF);
    final edge = Colors.white.withValues(alpha: onDark ? 0.42 : 0.62);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: SizedBox(
          width: width,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: const Alignment(-0.8, -1),
                end: const Alignment(0.8, 1),
                colors: [fillTop, fillMid, fillBot],
                stops: const [0, 0.45, 1],
              ),
              border: Border.all(color: edge, width: 0.9),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Specular highlight along the top edge.
                Align(
                  alignment: Alignment.topCenter,
                  child: IgnorePointer(
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        borderRadius: r,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withValues(alpha: onDark ? 0.48 : 0.65),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Soft inner glow just inside the rim.
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: r,
                      border: Border.all(color: Colors.white.withValues(alpha: onDark ? 0.22 : 0.35), width: 1.2),
                    ),
                  ),
                ),
                Center(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
