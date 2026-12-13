import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../state/ui_prefs.dart';

/// CP9v2 (Goutam): the exact SRJM-style lotus mandala — outer gold petals, inner cream
/// petals with vines, ornate circle and Guruji's photo. Cropped from his reference (the
/// mandala is not a standalone asset in the extracted SRJM app). The BACK (gold) layer
/// turns clockwise, the FRONT (cream) layer turns the other way, slowly and seamlessly;
/// the photo circle stays still.
const kMandalaBack = 'assets/brand/login/mandala_back.png';
const kMandalaFront = 'assets/brand/login/mandala_front.png';
const kMandalaCenter = 'assets/brand/login/mandala_center.png';

class LoginMandala extends StatefulWidget {
  const LoginMandala({super.key, this.size = 300});
  final double size;
  @override
  State<LoginMandala> createState() => _LoginMandalaState();
}

class _LoginMandalaState extends State<LoginMandala> with SingleTickerProviderStateMixin {
  // 120 s loop: gold 60 s/turn clockwise, cream 40 s/turn counter-clockwise.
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
  Widget build(BuildContext context) {
    final s = widget.size;
    Widget layer(String asset, {String? label}) => Image.asset(asset, width: s, height: s, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true, semanticLabel: label);
    return SizedBox(
      key: const ValueKey('login-mandala'),
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = _c.value;
          return Stack(alignment: Alignment.center, children: [
            Transform.rotate(angle: t * 2 * math.pi * 2, child: layer(kMandalaBack)),
            Transform.rotate(angle: -t * 2 * math.pi * 3, child: layer(kMandalaFront)),
            layer(kMandalaCenter, label: 'संत रामपाल जी महाराज'),
          ]);
        },
      ),
    );
  }
}
