import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/storage.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'overlays.dart';

/// CP8 (Goutam): the counter of the Sant Rampal Ji Maharaj app — a tally counter in the top
/// bar, left of settings. Big red button counts (with a click), the small one resets (asks
/// first); the count survives closing the app. Two looks (Goutam): the original DARK one
/// exactly as in the SRJM app and our LIGHT one; a switch on the counter screen changes it
/// and is remembered.
const kCounterIcon = 'assets/brand/counter_light.png';
const kCounterIconDark = 'assets/brand/counter_dark.png';

class NaamCounter extends ChangeNotifier {
  NaamCounter._();
  static final NaamCounter I = NaamCounter._();
  static const kKey = 'naam-counter';
  static const kThemeKey = 'naam-counter-theme';

  int get count => Store.I.getInt(kKey) ?? 0;

  /// The SRJM original (black) look; default is our light one.
  bool get dark => Store.I.getString(kThemeKey) == 'dark';

  Future<void> setDark(bool v) async {
    await Store.I.setString(kThemeKey, v ? 'dark' : 'light');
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

/// The top-bar button (SRJM's light counter icon).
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
          child: ListenableBuilder(
            listenable: NaamCounter.I,
            builder: (context, _) {
              final dark = NaamCounter.I.dark;
              return Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark ? Colors.black : Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GColors.gold.withValues(alpha: 0.7)),
                ),
                child: Image.asset(dark ? kCounterIconDark : kCounterIcon, width: size * (dark ? 0.8 : 0.62), height: size * (dark ? 0.8 : 0.62), filterQuality: FilterQuality.medium),
              );
            },
          ),
        ),
      );
}

Future<void> openCounter(BuildContext context) => showPop<void>(context, (ctx) => const _CounterSheet());

class _CounterSheet extends StatelessWidget {
  const _CounterSheet();

  Future<void> _reset(BuildContext context) async {
    final ok = await showPop<bool>(
      context,
      (ctx) => SheetCard(key: const ValueKey('counter-reset-confirm'), children: [
        Text('काउंटर रीसेट करें?', style: GText.sans(size: 17, weight: FontWeight.w700, color: GColors.maroon)),
        const SizedBox(height: 8),
        Text('गिनती ${NaamCounter.I.count} से 0 हो जाएगी।', style: GText.sans(size: 14, color: GColors.brown)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('रद्द करें')),
          const SizedBox(width: 6),
          FilledButton(
            key: const ValueKey('counter-reset-yes'),
            style: FilledButton.styleFrom(backgroundColor: GColors.maroon),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('रीसेट'),
          ),
        ]),
      ]),
    );
    if (ok == true) {
      await NaamCounter.I.reset();
      HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: NaamCounter.I,
        builder: (context, _) {
          final dark = NaamCounter.I.dark;
          final fg = dark ? Colors.white : GColors.maroon;
          final sub = dark ? Colors.white70 : GColors.muted;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                key: const ValueKey('counter-sheet'),
                color: dark ? Colors.black : GColors.paper,
                elevation: 16,
                borderRadius: BorderRadius.circular(22),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 10, 22),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Image.asset(dark ? kCounterIconDark : kCounterIcon, width: 30, height: 30),
                      const SizedBox(width: 10),
                      Expanded(child: Text('काउंटर', style: GText.sans(size: 19, weight: FontWeight.w800, color: fg))),
                      IconButton(key: const ValueKey('counter-close'), onPressed: () => Navigator.pop(context), icon: GIcon('x', size: 20, color: dark ? Colors.white : GColors.brown)),
                    ]),
                    const SizedBox(height: 4),
                    // Goutam: both looks, switchable right here (remembered).
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SegmentedButton<bool>(
                        key: const ValueKey('counter-theme'),
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          backgroundColor: dark ? const Color(0xFF1C1C1C) : Colors.white,
                          foregroundColor: dark ? Colors.white70 : GColors.brown,
                          selectedBackgroundColor: dark ? Colors.white : GColors.maroon,
                          selectedForegroundColor: dark ? Colors.black : Colors.white,
                          side: BorderSide(color: dark ? Colors.white24 : GColors.creamDark),
                        ),
                        segments: const [
                          ButtonSegment(value: true, label: Text('डार्क (मूल)', key: ValueKey('counter-theme-dark'))),
                          ButtonSegment(value: false, label: Text('लाइट', key: ValueKey('counter-theme-light'))),
                        ],
                        selected: {dark},
                        onSelectionChanged: (s) => NaamCounter.I.setDark(s.first),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('लाल बटन दबाकर गिनें · छोटा बटन रीसेट', style: GText.sans(size: 12.5, color: sub)),
                    const SizedBox(height: 16),
                    Center(
                      child: _Device(
                        dark: dark,
                        count: NaamCounter.I.count,
                        onCount: () {
                          HapticFeedback.lightImpact();
                          SystemSound.play(SystemSoundType.click);
                          NaamCounter.I.add();
                        },
                        onReset: () => _reset(context),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// The tally counter: the display, the big red button and the small reset button. DARK =
/// the SRJM original (black body, white rim); LIGHT = white body, dark rim.
class _Device extends StatelessWidget {
  const _Device({required this.dark, required this.count, required this.onCount, required this.onReset});
  final bool dark;
  final int count;
  final VoidCallback onCount;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    const w = 230.0, h = 300.0;
    final body = dark ? Colors.black : Colors.white;
    final rim = dark ? Colors.white : const Color(0xFF151515);
    final screen = dark ? Colors.black : const Color(0xFFF3F1EA);
    return SizedBox(
      width: w,
      height: h,
      child: Stack(children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              color: body,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(70), bottom: Radius.circular(100)),
              border: Border.all(color: rim, width: 12),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 8))],
            ),
          ),
        ),
        // display
        Positioned(
          left: 34,
          right: 34,
          top: 40,
          height: 78,
          child: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: screen,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: rim, width: 7),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 120),
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
                child: Text(
                  '$count',
                  key: ValueKey('counter-value-$count'),
                  style: TextStyle(fontFamily: 'monospace', fontSize: 40, fontWeight: FontWeight.w800, color: rim, letterSpacing: 2, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ),
        ),
        // small reset button
        Positioned(
          right: 40,
          top: 140,
          child: Semantics(
            button: true,
            label: 'रीसेट',
            child: Pressable(
              key: const ValueKey('counter-reset'),
              onTap: onReset,
              scale: 0.85,
              child: Container(width: 30, height: 30, decoration: BoxDecoration(color: rim, shape: BoxShape.circle)),
            ),
          ),
        ),
        // big red button
        Positioned(
          left: 0,
          right: 0,
          top: 160,
          child: Center(
            child: Semantics(
              button: true,
              label: 'गिनें',
              child: Pressable(
                key: const ValueKey('counter-add'),
                onTap: onCount,
                scale: 0.92,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF9A0000),
                    border: Border.all(color: rim, width: 4),
                    gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFC81E1E), Color(0xFF8A0000)]),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4))],
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
