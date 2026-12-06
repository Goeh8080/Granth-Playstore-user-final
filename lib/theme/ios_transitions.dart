import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute, CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import '../state/ui_prefs.dart';

/// Reduced motion: Settings "एनिमेशन: कम" or the OS accessibility setting.
bool granthReduceMotion([BuildContext? context]) {
  if (!UiPrefs.I.animations) return true;
  if (context != null && context.mounted) return MediaQuery.disableAnimationsOf(context);
  return false;
}

/// iOS-style slide + a short fade, with the edge back-swipe (via [GranthPageRoute]).
/// Used as the [PageTransitionsTheme] builder on every platform.
class GranthPageTransitionsBuilder extends PageTransitionsBuilder {
  const GranthPageTransitionsBuilder();

  static const theme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: GranthPageTransitionsBuilder(),
      TargetPlatform.iOS: GranthPageTransitionsBuilder(),
      TargetPlatform.macOS: GranthPageTransitionsBuilder(),
      TargetPlatform.linux: GranthPageTransitionsBuilder(),
      TargetPlatform.windows: GranthPageTransitionsBuilder(),
      TargetPlatform.fuchsia: GranthPageTransitionsBuilder(),
    },
  );

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (granthReduceMotion(context)) return child;
    final slid = const CupertinoPageTransitionsBuilder().buildTransitions<T>(route, context, animation, secondaryAnimation, child);
    // Keep the swipe linear and un-faded so the finger stays glued to the page.
    if (route.navigator?.userGestureInProgress == true) return slid;
    return FadeTransition(
      opacity: Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: animation, curve: const Interval(0, 0.45, curve: Curves.easeOut))),
      child: slid,
    );
  }
}

/// [CupertinoPageRoute] so the iOS edge back-swipe works on every platform,
/// plus the same short fade as [GranthPageTransitionsBuilder].
class GranthPageRoute<T> extends CupertinoPageRoute<T> {
  GranthPageRoute({required super.builder, super.settings, super.fullscreenDialog, super.maintainState});

  @override
  Duration get transitionDuration => granthReduceMotion() ? Duration.zero : const Duration(milliseconds: 350);

  @override
  Duration get reverseTransitionDuration => granthReduceMotion() ? Duration.zero : const Duration(milliseconds: 300);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (granthReduceMotion(context)) return child;
    final slid = super.buildTransitions(context, animation, secondaryAnimation, child);
    if (navigator?.userGestureInProgress == true) return slid;
    return FadeTransition(
      opacity: Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: animation, curve: const Interval(0, 0.45, curve: Curves.easeOut))),
      child: slid,
    );
  }
}

Route<T> granthRoute<T>({required WidgetBuilder builder, RouteSettings? settings, bool fullscreenDialog = false}) =>
    GranthPageRoute<T>(builder: builder, settings: settings, fullscreenDialog: fullscreenDialog);

/// Fade + scale for [showDialog]-style alerts. Instant when motion is reduced.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  final reduce = granthReduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor ?? const Color(0x59000000),
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 260),
    pageBuilder: (ctx, a, b) => SafeArea(child: Center(child: builder(ctx))),
    transitionBuilder: (ctx, a, b, child) {
      if (reduce) return child;
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween<double>(begin: 0.94, end: 1).animate(t), child: child),
      );
    },
  );
}
