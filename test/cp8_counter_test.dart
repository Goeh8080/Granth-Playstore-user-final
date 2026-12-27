import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/content_manifest.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/common.dart';
import 'package:granthprabandhan/widgets/naam_counter.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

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
    final settings = t.getRect(
      find.byWidgetPredicate((w) => w is GIcon && w.name == 'settings').first,
    );
    expect(btn.right, lessThan(settings.left));
    expect(settings.left - btn.right, lessThan(24));
    expect((btn.center.dy - settings.center.dy).abs(), lessThan(4));
  });

  testWidgets(
    'full page: count, reset to 0, persists; light/dark follow theme_mode',
    (t) async {
      await boot(t);
      await t.tap(find.byKey(const ValueKey('mast-counter')));
      await settle(t);
      expect(find.byKey(const ValueKey('counter-page')), findsOneWidget);
      expect(find.byKey(const ValueKey('counter-sheet')), findsNothing);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byKey(const ValueKey('counter-add')));
        await t.pump(const Duration(milliseconds: 200));
      }
      await settle(t);
      expect(find.text('3'), findsWidgets);
      expect(Store.I.getInt(NaamCounter.kKey), 3);

      await t.tap(find.byKey(const ValueKey('counter-reset')));
      await settle(t);
      expect(Store.I.getInt(NaamCounter.kKey), 0);
      expect(find.text('0'), findsWidgets);

      ContentManifest.I.debugSet(
        const ParsedContent(hasCounter: true, counterTheme: 'dark'),
      );
      await settle(t);
      final page = t.widget<Scaffold>(
        find.byKey(const ValueKey('counter-page')),
      );
      // Light mode only: even counter.theme 'dark' keeps the light counter page.
      expect(page.backgroundColor, const Color(0xFFFFF6EC));

      ContentManifest.I.debugSet(
        const ParsedContent(hasCounter: true, counterTheme: 'light'),
      );
      await settle(t);
      final light = t.widget<Scaffold>(
        find.byKey(const ValueKey('counter-page')),
      );
      expect(light.backgroundColor, const Color(0xFFFFF6EC));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('no overflow in the top bar on 320 dp, on every tab', (t) async {
    await boot(t, width: 320);
    for (final h in ['#/dashboard', '#/topics', '#/granths', '#/pramans']) {
      AppNav.I.go(h);
      await settle(t);
      expect(t.takeException(), isNull, reason: h);
      expect(
        find.byKey(const ValueKey('mast-counter')),
        findsOneWidget,
        reason: h,
      );
    }
  });

  testWidgets(
    'hero is a circle ~38% of the panel; logos ~29% with gaps so press-scale cannot overlap',
    (t) async {
      await boot(t);
      await t.tap(find.byKey(const ValueKey('mast-counter')));
      await settle(t);
      final frame = t.getRect(find.byKey(const ValueKey('counter-frame')));
      final hero = t.getRect(find.byKey(const ValueKey('counter-hero')));
      final l0 = t.getRect(find.byKey(const ValueKey('counter-logo-0')));
      final l3 = t.getRect(find.byKey(const ValueKey('counter-logo-3')));
      final count = t.getRect(find.byKey(const ValueKey('counter-count')));
      final add = t.getRect(find.byKey(const ValueKey('counter-add')));
      final screen = t.getSize(find.byKey(const ValueKey('counter-page')));
      expect(hero.width, closeTo(hero.height, 0.5), reason: 'hero must be a perfect circle (square box)');
      expect(hero.width / frame.width, closeTo(0.38, 0.03), reason: 'hero ~38% of panel width');
      expect(l0.width, closeTo(l0.height, 0.5), reason: 'logos are square');
      expect(l0.width / frame.width, inInclusiveRange(0.27, 0.31), reason: 'each logo ~29% of panel width');
      expect(l0.width, closeTo(t.getRect(find.byKey(const ValueKey('counter-logo-1'))).width, 0.5));
      expect(l0.width, closeTo(t.getRect(find.byKey(const ValueKey('counter-logo-5'))).width, 0.5));
      final l1 = t.getRect(find.byKey(const ValueKey('counter-logo-1')));
      final gap = l1.left - l0.right;
      expect(gap, inInclusiveRange(10, 14), reason: '10–14 dp between logos in a row');
      expect(gap, greaterThan(l0.width * 0.08), reason: '1.08× press-scale cannot overlap neighbours');
      expect(frame.height / frame.width, closeTo(1.2 + 40 / frame.width, 0.03), reason: 'panel is ~1.2× width plus 40 dp');
      expect(l0.top - hero.bottom, inInclusiveRange(16, 32), reason: 'a bit more space under the hero');
      expect(l3.top - l0.bottom, inInclusiveRange(16, 32), reason: 'a bit more space around the divider');
      expect(l0.top - hero.bottom, greaterThan(hero.height * 0.04 + l0.height * 0.04));
      expect(l3.top - l0.bottom, greaterThan(l0.height * 0.08));
      expect(hero.top - frame.top, inInclusiveRange(28, 60), reason: '~20 dp extra breathing room above the hero');
      expect(frame.bottom - l3.bottom, inInclusiveRange(28, 60), reason: '~20 dp extra breathing room below row 2');
      expect(count.width / screen.width, closeTo(0.40, 0.04), reason: 'count box ~40% of screen width');
      expect(add.width / screen.width, closeTo(0.42, 0.04), reason: 'Counter button ~42% of screen width');
      expect(screen.height - add.bottom, inInclusiveRange(36, 56), reason: 'button ~40–50dp above the safe area');
      final mid = (count.bottom + add.top) / 2;
      expect(frame.center.dy, closeTo(mid, 16), reason: 'panel is vertically centered between the top row and the button');
      GIcon iconOf() => t.widget<GIcon>(find.descendant(of: find.byKey(const ValueKey('counter-sound')), matching: find.byType(GIcon)));
      expect(iconOf().name, 'volume-2');
      await t.tap(find.byKey(const ValueKey('counter-sound')));
      await settle(t);
      expect(iconOf().name, 'volume-x');
      expect(find.byKey(const ValueKey('counter-reset')), findsOneWidget);
      expect(find.byKey(const ValueKey('counter-back')), findsOneWidget);
    },
  );

  testWidgets('hero and logos scale up while pressed and return on release, without changing layout', (t) async {
    await boot(t);
    await t.tap(find.byKey(const ValueKey('mast-counter')));
    await settle(t);
    AnimatedScale scaleOf(Key key) => t.widget<AnimatedScale>(
      find.descendant(of: find.byKey(key), matching: find.byType(AnimatedScale)),
    );
    Future<void> check(Key key) async {
      final before = t.getRect(find.byKey(key));
      expect(scaleOf(key).scale, 1.0);
      final g = await t.press(find.byKey(key));
      await t.pump();
      expect(scaleOf(key).scale, 1.08);
      expect(scaleOf(key).duration, const Duration(milliseconds: 120));
      expect(scaleOf(key).curve, Curves.easeOut);
      expect(t.getRect(find.byKey(key)), before, reason: 'scale is a transform; layout stays put');
      await g.up();
      await t.pump();
      expect(scaleOf(key).scale, 1.0);
      await t.pump(const Duration(milliseconds: 120));
      expect(t.getRect(find.byKey(key)), before);
    }
    await check(const ValueKey('counter-hero'));
    await check(const ValueKey('counter-logo-0'));
    await check(const ValueKey('counter-logo-5'));
    // Existing behaviour: only the Counter button counts; images do not.
    final n = NaamCounter.I.count;
    await t.tap(find.byKey(const ValueKey('counter-logo-1')));
    await settle(t);
    expect(NaamCounter.I.count, n);
    await t.tap(find.byKey(const ValueKey('counter-add')));
    await settle(t);
    expect(NaamCounter.I.count, n + 1);
  });
}
