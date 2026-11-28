import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/common.dart';
import 'package:granthprabandhan/widgets/naam_counter.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// CP8: the SRJM counter in the top bar, left of settings — counts, resets, persists, and has
/// both looks (dark original / light) with a remembered switch.
void main() {
  setUp(() async {
    await setUpApp();
  });

  Future<void> boot(WidgetTester t, {double width = 412}) async {
    await t.binding.setSurfaceSize(Size(width, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
  }

  testWidgets('button sits just left of settings in the top bar', (t) async {
    await boot(t);
    final btn = t.getRect(find.byKey(const ValueKey('mast-counter')));
    final settings = t.getRect(find.byWidgetPredicate((w) => w is GIcon && w.name == 'settings').first);
    expect(btn.right, lessThan(settings.left));
    expect(settings.left - btn.right, lessThan(24));
    expect((btn.center.dy - settings.center.dy).abs(), lessThan(4));
  });

  testWidgets('count, reset (asks first), persists; theme switch remembered', (t) async {
    await boot(t);
    await t.tap(find.byKey(const ValueKey('mast-counter')));
    await settle(t);
    expect(find.byKey(const ValueKey('counter-sheet')), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(const ValueKey('counter-add')));
      await t.pump(const Duration(milliseconds: 200));
    }
    await settle(t);
    expect(find.text('3'), findsWidgets);
    expect(Store.I.getInt(NaamCounter.kKey), 3, reason: 'saved for the next app start');

    expect(NaamCounter.I.dark, isFalse, reason: 'light by default');
    await t.tap(find.byKey(const ValueKey('counter-theme-dark')));
    await settle(t);
    expect(Store.I.getString(NaamCounter.kThemeKey), 'dark');
    final m = t.widget<Material>(find.byKey(const ValueKey('counter-sheet')));
    expect(m.color, Colors.black, reason: 'the SRJM original look');

    await t.tap(find.byKey(const ValueKey('counter-reset')));
    await settle(t);
    expect(find.byKey(const ValueKey('counter-reset-confirm')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('counter-reset-yes')));
    await settle(t);
    expect(Store.I.getInt(NaamCounter.kKey), 0);

    await t.tap(find.byKey(const ValueKey('counter-theme-light')));
    await settle(t);
    expect(Store.I.getString(NaamCounter.kThemeKey), 'light');
    expect(t.takeException(), isNull);
  });

  testWidgets('no overflow in the top bar on 320 dp, on every tab', (t) async {
    await boot(t, width: 320);
    for (final h in ['#/dashboard', '#/topics', '#/granths', '#/pramans']) {
      AppNav.I.go(h);
      await settle(t);
      expect(t.takeException(), isNull, reason: h);
      expect(find.byKey(const ValueKey('mast-counter')), findsOneWidget, reason: h);
    }
  });
}
