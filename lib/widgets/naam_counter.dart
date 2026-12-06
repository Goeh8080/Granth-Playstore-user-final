import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/admin_media.dart';
import '../services/content_manifest.dart';
import '../services/storage.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'liquid_glass.dart';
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
      child: LiquidGlass(
        width: size,
        height: size,
        radius: size / 2,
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

Future<void> openCounter(BuildContext context) => Navigator.of(
  context,
).push(granthRoute<void>(builder: (_) => const CounterPage()));

/// Full-page counter: dark look is a 100 % copy of the reference; light look uses a
/// peach-and-white field, a shining gold frame, and gold-rimmed pills.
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
          backgroundColor: dark
              ? const Color(0xFF0B0B0D)
              : const Color(0xFFFFF6EC),
          body: Column(
            children: [
              const _CounterAppBar(),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: dark
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF141416), Color(0xFF0B0B0D)],
                          )
                        : const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFFFBF6),
                              Color(0xFFF8D7C0),
                              Color(0xFFFFF3E8),
                            ],
                          ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      children: [
                        _TopBar(dark: dark),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: _Frame(dark: dark),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                          child: _CounterPill(
                            dark: dark,
                            onTap: () => _tick(dark),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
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

class _CounterAppBar extends StatelessWidget {
  const _CounterAppBar();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFFE85A1F), Color(0xFFD32F2F), Color(0xFFB71C1C)],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(4, top, 12, 10),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                IconButton(
                  key: const ValueKey('counter-back'),
                  tooltip: 'वापस',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.arrow_back,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Counter',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final icon = dark ? Colors.white : GColors.maroon;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('counter-reset'),
            tooltip: 'रीसेट',
            onPressed: () async {
              await NaamCounter.I.reset();
              HapticFeedback.mediumImpact();
            },
            icon: Icon(Icons.replay, color: icon, size: 26),
          ),
          Expanded(
            child: Center(
              child: _CountPill(dark: dark, count: NaamCounter.I.count),
            ),
          ),
          IconButton(
            key: const ValueKey('counter-sound'),
            tooltip: NaamCounter.I.soundOn ? 'ध्वनि बंद' : 'ध्वनि चालू',
            onPressed: () => NaamCounter.I.setSound(!NaamCounter.I.soundOn),
            icon: Icon(
              NaamCounter.I.soundOn
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              color: icon,
              size: 26,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.dark, required this.count});
  final bool dark;
  final int count;

  @override
  Widget build(BuildContext context) {
    final border = dark ? const Color(0xFFC5C5C8) : GColors.gold;
    final fill = dark ? Colors.black : const Color(0xFFFFFBF6);
    final fg = dark ? Colors.white : GColors.maroon;
    return Container(
      key: const ValueKey('counter-count'),
      constraints: const BoxConstraints(minWidth: 168, minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: dark ? 2.2 : 2.0),
        boxShadow: dark
            ? [const BoxShadow(color: Color(0x55FFFFFF), blurRadius: 0.5)]
            : [
                BoxShadow(
                  color: GColors.gold.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      alignment: Alignment.center,
      child: Text(
        '$count',
        style: TextStyle(
          color: fg,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _CounterPill extends StatelessWidget {
  const _CounterPill({required this.dark, required this.onTap});
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = dark ? const Color(0xFFC5C5C8) : GColors.gold;
    final fill = dark ? Colors.black : const Color(0xFFFFFBF6);
    final fg = dark ? Colors.white : GColors.maroon;
    return Pressable(
      key: const ValueKey('counter-add'),
      onTap: onTap,
      scale: 0.97,
      child: Container(
        constraints: const BoxConstraints(minWidth: 200, minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 12),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: border, width: dark ? 2.2 : 2.0),
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: GColors.gold.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        alignment: Alignment.center,
        child: Text(
          'Counter',
          style: TextStyle(
            color: fg,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.none,
          ),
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
    final border = dark ? const Color(0xFFD0D0D4) : GColors.gold;
    final fill = dark ? const Color(0xFF1A1A1D) : const Color(0xFFFFF8F0);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        gradient: dark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF2A2A2E),
                  Color(0xFF161618),
                  Color(0xFF242428),
                ],
              )
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFBF7), Color(0xFFFBE6D4)],
              ),
        border: Border.all(color: border, width: 1.6),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: _Corners()),
          LayoutBuilder(
            builder: (context, c) {
              // Hero is a perfect circle ~40% of the panel width, top centre.
              // Each logo is a square ~30% of the panel width (three nearly fill a
              // row with small gaps). Leftover height is split into three equal
              // spacers: above the hero, between hero and row 1, and below row 2.
              // The divider sits tight between the two rows. Scale down only when
              // a short panel would otherwise overflow.
              const padH = 14.0;
              const divPadV = 6.0;
              const divLine = 1.0;
              const divH = divPadV * 2 + divLine;
              const minSpacer = 8.0;
              final innerW = math.max(0.0, c.maxWidth - padH * 2);
              var hero = math.min(c.maxWidth * 0.40, innerW);
              var logo = math.min(
                c.maxWidth * 0.30,
                math.max(0.0, (innerW - 12) / 3),
              );
              final innerH = c.maxHeight;
              final minSpacers = minSpacer * 3;
              final needed = hero + logo * 2 + divH + minSpacers;
              if (innerH.isFinite && needed > innerH) {
                final scale = (innerH - divH - minSpacers) / (hero + logo * 2);
                if (scale < 1 && scale > 0) {
                  hero *= scale;
                  logo *= scale;
                }
              }
              final spacer = innerH.isFinite
                  ? math.max(minSpacer, (innerH - hero - logo * 2 - divH) / 3)
                  : minSpacer;
              final divColor = dark
                  ? const Color(0xFFB8B8BC)
                  : const Color(0xFFC4C0B8);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: padH),
                child: Column(
                  children: [
                    SizedBox(height: spacer),
                    Center(
                      child: SizedBox.square(
                        key: const ValueKey('counter-hero'),
                        dimension: hero,
                        child: const _HeroPhoto(),
                      ),
                    ),
                    SizedBox(height: spacer),
                    SizedBox(
                      height: logo,
                      child: _DeityRow(start: 0, size: logo),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: innerW * 0.075,
                        vertical: divPadV,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: divColor, width: divLine),
                          ),
                        ),
                        child: const SizedBox(
                          width: double.infinity,
                          height: divLine,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: logo,
                      child: _DeityRow(start: 3, size: logo),
                    ),
                    SizedBox(height: spacer),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
    return KeyedSubtree(
      key: const ValueKey('counter-frame'),
      child: panel,
    ); // no shine on Counter logos or the frame
  }
}

class _Corners extends StatelessWidget {
  const _Corners();
  @override
  Widget build(BuildContext context) {
    final dark = counterPageIsDark(context);
    Widget corner({bool fx = false, bool fy = false}) {
      Widget im = Image.asset(
        kBundledCounterCorner,
        width: 78,
        height: 54,
        fit: BoxFit.contain,
        color: dark ? const Color(0xFFE8E8EA) : GColors.goldLight,
        colorBlendMode: BlendMode.srcATop,
        filterQuality: FilterQuality.medium,
      );
      if (fx || fy) {
        im = Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(
            fx ? -1.0 : 1.0,
            fy ? -1.0 : 1.0,
            1,
          ),
          child: im,
        );
      }
      return im;
    }

    return Stack(
      children: [
        Positioned(top: 2, left: 2, child: corner()),
        Positioned(top: 2, right: 2, child: corner(fx: true)),
        Positioned(bottom: 2, left: 2, child: corner(fy: true)),
        Positioned(bottom: 2, right: 2, child: corner(fx: true, fy: true)),
      ],
    );
  }
}

class _HeroPhoto extends StatelessWidget {
  const _HeroPhoto();
  @override
  Widget build(BuildContext context) {
    final url = ContentManifest.I.counterHeroUrl;
    return _CfgImg(url: url, asset: kBundledCounterHero, fit: BoxFit.contain);
  }
}

class _DeityRow extends StatelessWidget {
  const _DeityRow({required this.start, required this.size});
  final int start;
  final double size;
  @override
  Widget build(BuildContext context) {
    final all = ContentManifest.I.counterDeities;
    final row = <CounterDeityCfg>[];
    for (var i = start; i < start + 3; i++) {
      row.add(
        i < all.length
            ? all[i]
            : kBundledCounterDeities[i.clamp(
                0,
                kBundledCounterDeities.length - 1,
              )],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < row.length; i++)
          SizedBox(
            key: ValueKey('counter-logo-${start + i}'),
            width: size,
            height: size,
            child: _CfgImg(
              url: row[i].url,
              asset: row[i].asset,
              fit: BoxFit.contain,
            ),
          ),
      ],
    );
  }
}

class _CfgImg extends StatelessWidget {
  const _CfgImg({this.url, required this.asset, this.fit = BoxFit.contain});
  final String? url;
  final String asset;
  final BoxFit fit;

  static final bool _inTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  Widget build(BuildContext context) {
    // Always a square box, decoded as a square, so a wide-short constraint
    // cannot squash the bitmap into an oval. BoxFit.contain keeps aspect.
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
          final logical = math.max(
            c.maxWidth.isFinite ? c.maxWidth : 0,
            c.maxHeight.isFinite ? c.maxHeight : 0,
          );
          final side = logical > 0
              ? (logical * dpr).ceil().clamp(64, 1600)
              : null;
          Widget fallback() => Image.asset(
            asset,
            fit: fit,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            cacheWidth: side,
            cacheHeight: side,
          );
          if (_inTest || url == null || url!.isEmpty) return fallback();
          return Image.network(
            url!,
            fit: fit,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            cacheWidth: side,
            cacheHeight: side,
            errorBuilder: (_, _, _) => fallback(),
          );
        },
      ),
    );
  }
}
