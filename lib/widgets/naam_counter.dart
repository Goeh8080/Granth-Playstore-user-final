import 'dart:async';
import '../util/io.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/admin_media.dart';
import '../services/content_manifest.dart';
import '../services/storage.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'counter_sound.dart';
import '../theme/ios_transitions.dart';

/// Persistent naam / jaap counter. The count survives closing the app.
class NaamCounter extends ChangeNotifier {
  NaamCounter._();
  static final NaamCounter I = NaamCounter._();
  static const kKey = 'naam-counter';
  static const kThemeKey = 'naam-counter-theme';
  static const kSoundKey = 'naam-counter-sound';

  int get count => Store.I.getInt(kKey) ?? 0;

  /// Legacy store flag (kept so older installs are not rewritten). The page itself
  /// follows the app theme, or `counter.theme` from remote config.
  bool get dark => Store.I.getString(kThemeKey) == 'dark';

  Future<void> setDark(bool v) async {
    await Store.I.setString(kThemeKey, v ? 'dark' : 'light');
    notifyListeners();
  }

  bool get soundOn {
    final v = Store.I.getString(kSoundKey);
    if (v == 'on') return true;
    if (v == 'off') return false;
    return true;
  }

  Future<void> setSound(bool v) async {
    await Store.I.setString(kSoundKey, v ? 'on' : 'off');
    notifyListeners();
  }

  Future<void> add() async {
    await Store.I.setInt(kKey, count + 1);
    notifyListeners();
  }

  Future<void> reset() async {
    await Store.I.setInt(kKey, 0);
    notifyListeners();
  }
}

/// Whether the counter page should use the dark (reference) look.
bool counterPageIsDark(BuildContext context) {
  final mode = ContentManifest.I.counterTheme;
  if (mode == 'dark') return true;
  if (mode == 'light') return false;
  return Theme.of(context).brightness == Brightness.dark;
}

/// Top-bar entry, styled exactly like the Settings [_MastBtn] (44/38, white 8 %
/// fill, gold 45 % border, 12 radius) with a redesigned gold counter mark.
class CounterMastButton extends StatelessWidget {
  const CounterMastButton({super.key, this.size = 44});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'काउंटर',
    child: Pressable(
      key: const ValueKey('mast-counter'),
      onTap: () => openCounter(context),
      scale: 0.9,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: GColors.gold.withValues(alpha: 0.45)),
        ),
        child: const CounterLogo(size: 20, color: GColors.goldLight),
      ),
    ),
  );
}

/// Compact redesigned counter logo (mechanical tally: display + button).
class CounterLogo extends StatelessWidget {
  const CounterLogo({
    super.key,
    this.size = 20,
    this.color = GColors.goldLight,
  });
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CounterLogoPainter(color));
}

class _CounterLogoPainter extends CustomPainter {
  const _CounterLogoPainter(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.shortestSide * 0.09
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color.withValues(alpha: 0.18);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        s.width * 0.12,
        s.height * 0.08,
        s.width * 0.76,
        s.height * 0.84,
      ),
      Radius.circular(s.width * 0.16),
    );
    c.drawRRect(body, fill);
    c.drawRRect(body, p);
    final window = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        s.width * 0.26,
        s.height * 0.18,
        s.width * 0.48,
        s.height * 0.34,
      ),
      Radius.circular(s.width * 0.08),
    );
    c.drawRRect(window, Paint()..color = color.withValues(alpha: 0.22));
    c.drawRRect(window, p);
    // click button (no tally marks — the mast logo is a clean display + button)
    final r = s.shortestSide * 0.13;
    final o = Offset(s.width * 0.50, s.height * 0.68);
    c.drawCircle(o, r, Paint()..color = color.withValues(alpha: 0.35));
    c.drawCircle(o, r, p);
  }

  @override
  bool shouldRepaint(covariant _CounterLogoPainter old) => old.color != color;
}

/// Decodes every bundled Counter picture into Flutter's image cache once, right after the
/// first frame, so opening the Counter shows all images instantly instead of decoding them
/// on the spot. Admin-provided Counter images (if any) are warmed too. Errors are ignored.
bool _counterPrecacheStarted = false;
Future<void> precacheCounterImages(BuildContext context) async {
  if (_counterPrecacheStarted) return;
  _counterPrecacheStarted = true;
  Future<void> warm(ImageProvider p) async {
    try {
      await precacheImage(p, context, onError: (_, _) {});
    } catch (_) {}
  }

  for (final a in [kBundledCounterHero, kBundledCounterCorner, for (final d in kBundledCounterDeities) d.asset]) {
    if (!context.mounted) return;
    await warm(AssetImage(a));
  }
  if (_CfgImg._inTest || !context.mounted) return;
  final urls = <String>{
    if ((ContentManifest.I.counterHeroUrl ?? '').isNotEmpty) ContentManifest.I.counterHeroUrl!,
    for (final d in ContentManifest.I.counterDeities)
      if ((d.url ?? '').isNotEmpty) d.url!,
  };
  for (final u in urls) {
    if (!context.mounted) return;
    await warm(NetworkImage(u));
  }
}

Future<void> openCounter(BuildContext context) => Navigator.of(
  context,
).push(granthRoute<void>(builder: (_) => const CounterPage()));

/// Full-page counter: copies the SRJM reference (yellow-to-maroon header, square
/// glossy panel, silver-bordered count and button). Light mode keeps a peach field.
class CounterPage extends StatelessWidget {
  const CounterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([NaamCounter.I, ContentManifest.I]),
      builder: (context, _) {
        final dark = counterPageIsDark(context);
        unawaited(CounterSound.I.ensureLoaded());
        return Scaffold(
          key: const ValueKey('counter-page'),
          backgroundColor: dark ? const Color(0xFF0D1015) : const Color(0xFFFFF6EC),
          body: Column(children: [
            const _CounterAppBar(),
            Expanded(
              child: SafeArea(
                top: false,
                child: LayoutBuilder(builder: (context, c) {
                  final pageW = c.maxWidth;
                  return Column(children: [
                    _TopBar(dark: dark, pageWidth: pageW),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: LayoutBuilder(builder: (context, inner) {
                          final w = inner.maxWidth;
                          final h = w * 1.2 + 40;
                          final frame = _Frame(dark: dark);
                          if (h <= inner.maxHeight) return Center(child: frame);
                          // Short surfaces: scale the panel as a unit so the button stays on-screen.
                          return FittedBox(fit: BoxFit.contain, child: SizedBox(width: w, height: h, child: frame));
                        }),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 46),
                      child: Center(child: _CounterPill(dark: dark, pageWidth: pageW, onTap: () => _tick(dark))),
                    ),
                  ]);
                }),
              ),
            ),
          ]),
        );
      },
    );
  }

  static Future<void> _tick(bool dark) async {
    CounterSound.I.play();
    HapticFeedback.lightImpact();
    await NaamCounter.I.add();
  }
}

/// Tall header: diagonal yellow → orange → maroon, status bar in the same yellow,
/// strongly rounded only at the bottom-left. Back arrow + left-aligned title.
class _CounterAppBar extends StatelessWidget {
  const _CounterAppBar();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7C600), Color(0xFFE8821A), Color(0xFF9B1111)],
        ),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(36)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, top, 16, 0),
        child: SizedBox(
          height: 100,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Row(children: [
              IconButton(
                key: const ValueKey('counter-back'),
                tooltip: 'वापस',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const GIcon('arrow-left', size: 24, color: Color(0xFFFFFFFF)),
              ),
              const Text(
                'Counter',
                style: TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none,
                  letterSpacing: 0.2,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.dark, required this.pageWidth});
  final bool dark;
  final double pageWidth;

  @override
  Widget build(BuildContext context) {
    final icon = dark ? const Color(0xFFFFFFFF) : GColors.maroon;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Row(children: [
        IconButton(
          key: const ValueKey('counter-reset'),
          tooltip: 'रीसेट',
          onPressed: () async {
            await NaamCounter.I.reset();
            HapticFeedback.mediumImpact();
          },
          icon: GIcon('rotate-ccw', size: 26, color: icon),
        ),
        Expanded(child: Center(child: _CountPill(pageWidth: pageWidth))),
        IconButton(
          key: const ValueKey('counter-sound'),
          tooltip: NaamCounter.I.soundOn ? 'ध्वनि बंद' : 'ध्वनि चालू',
          onPressed: () => NaamCounter.I.setSound(!NaamCounter.I.soundOn),
          icon: GIcon(NaamCounter.I.soundOn ? 'volume-2' : 'volume-x', size: 26, color: icon),
        ),
      ]),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.pageWidth});
  final double pageWidth;

  @override
  Widget build(BuildContext context) {
    final dark = counterPageIsDark(context);
    final w = pageWidth * 0.40;
    return SizedBox(
      key: const ValueKey('counter-count'),
      width: w,
      height: 44,
      child: _MetalShell(
        dark: dark,
        radius: 14,
        stroke: 2.6,
        fill: dark ? Colors.black : const Color(0xFFFFFBF6),
        child: Center(
          child: Text(
            '${NaamCounter.I.count}',
            style: TextStyle(
              color: dark ? Colors.white : GColors.maroon,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

class _CounterPill extends StatelessWidget {
  const _CounterPill({required this.dark, required this.pageWidth, required this.onTap});
  final bool dark;
  final double pageWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = pageWidth * 0.42;
    return Pressable(
      key: const ValueKey('counter-add'),
      onTap: onTap,
      scale: 0.97,
      child: SizedBox(
        width: w,
        height: 52,
        child: _MetalShell(
          dark: dark,
          radius: 14,
          stroke: 2.6,
          fill: dark ? Colors.black : const Color(0xFFFFFBF6),
          child: Center(
            child: Text(
              'Counter',
              style: TextStyle(
                color: dark ? Colors.white : GColors.maroon,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thick metallic silver (dark) or gold (light) gradient border around a fill.
class _MetalShell extends StatelessWidget {
  const _MetalShell({required this.dark, required this.radius, required this.stroke, required this.fill, required this.child});
  final bool dark;
  final double radius;
  final double stroke;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = dark
        ? const [Color(0xFFF4F4F6), Color(0xFF9A9AA2), Color(0xFFECECF0), Color(0xFF7A7A82), Color(0xFFF8F8FA)]
        : const [Color(0xFFF3E0A8), Color(0xFFC9A84C), Color(0xFFFFF1C2), Color(0xFF8A6A1C), Color(0xFFE2C97E)];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
      child: Padding(
        padding: EdgeInsets.all(stroke),
        child: DecoratedBox(
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(math.max(0, radius - stroke))),
          child: child,
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    // ~1.2× width plus 20 dp inner padding above the hero and below row 2.
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      const padH = 8.0;
      const padTop = 30.0;
      const padBot = 30.0;
      const gapHero = 20.0;
      const divPadV = 10.0;
      const divLine = 1.0;
      const logoGap = 12.0;
      final panelH = w * 1.2 + 40;
      final innerW = math.max(0.0, w - padH * 2);
      var hero = w * 0.38;
      // ~29% of panel width, with 12 dp gutters so a 1.08× press-scale cannot overlap.
      var logo = math.min(w * 0.29, math.max(0.0, (innerW - logoGap * 2) / 3));
      hero = math.min(hero, innerW);
      final innerRing = const Color(0xFFC8C8CC);
      final outerRing = dark ? const Color(0xFFE8E8EA) : GColors.gold;
      final divColor = dark ? const Color(0xFFB8B8BC) : const Color(0xFFC4C0B8);
      final panel = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: outerRing, width: 1.3),
          gradient: dark
              ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A2A2A), Color(0xFF1A1A1A)])
              : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFBF7), Color(0xFFFBE6D4)]),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: dark ? innerRing : GColors.goldLight, width: 0.9),
            ),
            child: Stack(fit: StackFit.expand, children: [
              if (dark) const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _GlarePainter()))),
              const Positioned.fill(child: _Corners()),
              Padding(
                padding: const EdgeInsets.fromLTRB(padH, padTop, padH, padBot),
                child: Column(
                  children: [
                    const Spacer(),
                    Center(
                      child: SizedBox.square(
                        key: const ValueKey('counter-hero'),
                        dimension: hero,
                        child: _PressScale(child: _HeroDisc(size: hero)),
                      ),
                    ),
                    const SizedBox(height: gapHero),
                    SizedBox(height: logo, child: _DeityRow(start: 0, size: logo, gap: logoGap)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: innerW * 0.08, vertical: divPadV),
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: divColor, width: divLine))),
                        child: const SizedBox(width: double.infinity, height: divLine),
                      ),
                    ),
                    SizedBox(height: logo, child: _DeityRow(start: 3, size: logo, gap: logoGap)),
                    const Spacer(),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
      return SizedBox(width: w, height: panelH, child: KeyedSubtree(key: const ValueKey('counter-frame'), child: panel));
    });
  }
}

/// Soft diagonal glass glare (top-left → bottom-right), 2–3 translucent streaks.
class _GlarePainter extends CustomPainter {
  const _GlarePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)));
    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0x00FFFFFF),
        Color(0x18FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x14FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x10FFFFFF),
        Color(0x00FFFFFF),
      ],
      stops: [0.00, 0.10, 0.18, 0.38, 0.48, 0.56, 0.72, 0.82, 0.92],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Corners extends StatelessWidget {
  const _Corners();
  @override
  Widget build(BuildContext context) {
    final dark = counterPageIsDark(context);
    final tint = dark ? const Color(0xFFE8E8EA) : GColors.goldLight;
    Widget corner({bool fx = false, bool fy = false}) {
      Widget im = Image.asset(
        kBundledCounterCorner,
        width: 78,
        height: 54,
        fit: BoxFit.contain,
        color: tint,
        colorBlendMode: BlendMode.srcATop,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
      if (fx || fy) {
        im = Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(fx ? -1.0 : 1.0, fy ? -1.0 : 1.0, 1),
          child: im,
        );
      }
      return im;
    }
    return Stack(children: [
      Positioned(top: 1, left: 1, child: corner()),
      Positioned(top: 1, right: 1, child: corner(fx: true)),
      Positioned(bottom: 1, left: 1, child: corner(fy: true)),
      Positioned(bottom: 1, right: 1, child: corner(fx: true, fy: true)),
    ]);
  }
}

/// White disc with a thick bevelled metallic silver ring (~6 dp) and a highlight.
class _HeroDisc extends StatelessWidget {
  const _HeroDisc({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    const ring = 6.0;
    return CustomPaint(
      painter: const _BevelRingPainter(),
      child: Padding(
        padding: const EdgeInsets.all(ring),
        child: ClipOval(child: const _HeroPhoto()),
      ),
    );
  }
}

class _BevelRingPainter extends CustomPainter {
  const _BevelRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;
    const sw = 6.0;
    final rect = Rect.fromCircle(center: c, radius: r);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFC0C0C6), Color(0xFF8A8A90), Color(0xFFF0F0F4), Color(0xFF9A9AA2), Color(0xFFE8E8EE)],
      ).createShader(rect);
    canvas.drawCircle(c, r - sw / 2, ring);
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0x66FFFFFF);
    canvas.drawCircle(c, r - sw + 0.8, inner);
    final hi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCCFFFFFF);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r - 2.0), 3.5, 1.3, false, hi);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeroPhoto extends StatelessWidget {
  const _HeroPhoto();
  @override
  Widget build(BuildContext context) {
    final url = ContentManifest.I.counterHeroUrl;
    return _CfgImg(url: url, asset: kBundledCounterHero, fit: BoxFit.cover);
  }
}

class _DeityRow extends StatelessWidget {
  const _DeityRow({required this.start, required this.size, required this.gap});
  final int start;
  final double size;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final all = ContentManifest.I.counterDeities;
    final row = <CounterDeityCfg>[];
    for (var i = start; i < start + 3; i++) {
      row.add(i < all.length ? all[i] : kBundledCounterDeities[i.clamp(0, kBundledCounterDeities.length - 1)]);
    }
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < row.length; i++) ...[
        if (i > 0) SizedBox(width: gap),
        SizedBox(
          key: ValueKey('counter-logo-${start + i}'),
          width: size,
          height: size,
          child: _PressScale(child: _CfgImg(url: row[i].url, asset: row[i].asset, fit: BoxFit.contain)),
        ),
      ],
    ]);
  }
}

/// Scales an image up slightly while the finger is down, without changing layout.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});
  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  var _down = false;

  void _set(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    // Listener fires on pointer down immediately (GestureDetector onTapDown waits ~100ms).
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: _down ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

class _CfgImg extends StatelessWidget {
  const _CfgImg({this.url, required this.asset, this.fit = BoxFit.contain});
  final String? url;
  final String asset;
  final BoxFit fit;

  static final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  Widget build(BuildContext context) {
    // Always a square box, decoded as a square, so a wide-short constraint
    // cannot squash the bitmap into an oval. BoxFit keeps aspect (contain/cover).
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (context, c) {
        // No cacheWidth/cacheHeight here: startup precache (precacheCounterImages) decodes the
        // bundled files at native size, and a resized decode would be a different cache entry,
        // so the Counter would decode again on open.
        Widget fallback() => Image.asset(asset, fit: fit, filterQuality: FilterQuality.medium, gaplessPlayback: true);
        if (_inTest || url == null || url!.isEmpty) return fallback();
        // Admin image: keep the bundled picture visible underneath until the network image
        // has its first frame, so the slot is never blank.
        return Stack(fit: StackFit.expand, children: [
          fallback(),
          Image.network(
            url!,
            fit: fit,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, syncLoaded) => (syncLoaded || frame != null) ? child : const SizedBox.shrink(),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ]);
      }),
    );
  }
}
