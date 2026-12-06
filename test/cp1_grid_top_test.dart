import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/common.dart';
import 'package:granthprabandhan/widgets/granth_view_setting.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle, firstRowCards;

/// Checkpoint 1 (Goutam): the 1×1 / 2×2 / 3×3 switch sits in the page header, right side,
/// just above the "Multiple … PDF" button; the search bar below is full width.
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

  Finder grid() => find.byType(GridSwitch);

  testWidgets('topics: switch is above the Multiple topic PDF button; search is full width', (t) async {
    await boot(t);
    AppNav.I.go('#/topics');
    await settle(t);
    expect(grid(), findsOneWidget);
    final g = t.getRect(grid());
    final pill = t.getRect(find.text('Multiple topic PDF'));
    final search = t.getRect(find.byType(SearchField));
    final mastSettings = t.getRect(find.byWidgetPredicate((w) => w is GIcon && w.name == 'settings').first);
    expect(g.top, greaterThan(mastSettings.bottom), reason: 'not in the maroon top bar');
    expect(g.bottom, lessThanOrEqualTo(pill.top + 1), reason: 'stacked above the PDF button');
    expect(g.right, closeTo(search.right, 24), reason: 'right side of the header');
    expect(g.bottom, lessThan(search.top), reason: 'not beside the search bar');
    expect(search.width, greaterThan(360), reason: 'full-width search on 412 dp');

    expect(firstRowCards(t), 2);
    await t.tap(find.byKey(const ValueKey('grid-1')).first);
    await settle(t);
    expect(t.takeException(), isNull);
    expect(Store.I.getInt(Store.kTopicCols), 1);
    expect(firstRowCards(t), 1);
    await t.tap(find.descendant(of: grid(), matching: find.byKey(const ValueKey('grid-2'))));
    await settle(t);
    expect(Store.I.getInt(Store.kTopicCols), 2);
    expect(firstRowCards(t), 2);
  });

  testWidgets('granths: 3×3 above Multiple granth PDF, still persists', (t) async {
    await boot(t);
    AppNav.I.go('#/granths?all=1');
    await settle(t);
    final g = t.getRect(grid());
    final pill = t.getRect(find.text('Multiple granth PDF'));
    expect(g.bottom, lessThanOrEqualTo(pill.top + 1));
    await t.tap(find.descendant(of: grid(), matching: find.byKey(const ValueKey('grid-3'))));
    await settle(t);
    expect(t.takeException(), isNull);
    expect(Store.I.getInt(Store.kGranthCols), 3);
    expect(firstRowCards(t), 3);
  });

  testWidgets('every screen with the switch: header placement, full-width search, no overflow at 320 dp', (t) async {
    await boot(t, width: 320);
    for (final h in ['#/topics', '#/granths', '#/granths?all=1', '#/granths?r=hindu', '#/pramans', '#/gallery']) {
      AppNav.I.go(h);
      await settle(t);
      expect(t.takeException(), isNull, reason: h);
      expect(grid(), findsOneWidget, reason: h);
      final search = t.getRect(find.byType(SearchField));
      expect(t.getRect(grid()).bottom, lessThan(search.top), reason: '$h: switch above, not beside, the search');
      final toggle = find.byType(GranthViewToggle);
      if (toggle.evaluate().isNotEmpty) {
        final tog = t.getRect(toggle);
        expect(tog.top, lessThan(search.bottom), reason: '$h: folder/list toggle sits beside search');
        expect(search.width + tog.width, greaterThan(270), reason: '$h search + view toggle fill the row on 320 dp');
        expect(search.width, greaterThan(180), reason: '$h search stays usable beside the toggle');
      } else {
        expect(search.width, greaterThan(270), reason: '$h search is full width on 320 dp');
      }
    }
  });
}
