import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/screens/bhakti_bodh.dart';
import 'package:granthprabandhan/services/media_manifest.dart';
import 'package:granthprabandhan/state/router.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// CP10: भक्ति बोध — only from the ☰ menu; two square cards; 3 aartis; every eBook-app book by
/// link (nothing bundled).
void main() {
  setUp(() async {
    await setUpApp();
  });

  test('books are remote links, all on jagatgururampalji.org, no duplicates', () {
    expect(kGurujiBooks.length, 26);
    expect(kGurujiBooks.map((b) => b.file).toSet().length, kGurujiBooks.length);
    expect({for (final b in kGurujiBooks) b.file: b.title}['kkkr.pdf'], 'करौंथा काण्ड का रहस्य');
    expect({for (final b in kGurujiBooks) b.file: b.title}['aag.pdf'], 'अद्वितीय आध्यात्मिक ज्ञान');
    for (final b in kGurujiBooks) {
      expect(b.url, startsWith('https://www.jagatgururampalji.org/'));
      expect(b.url, endsWith('.pdf'));
    }
    expect(kAartis.map((a) => a.id), ['morning', 'noon', 'evening']);
    expect(aartiVideo('morning'), MediaManifest.I.videoFor('aarti', target: 'morning'));
  });

  testWidgets('menu → भक्ति बोध → two square cards → aarti list and books', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
    expect(find.text('भक्ति बोध'), findsNothing, reason: 'not on the dashboard');
    AppNav.I.toggleMenu();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('nav-flower-2')));
    await settle(t);
    expect(find.byType(BhaktiBodhPage), findsOneWidget);
    final a = t.getRect(find.byKey(const ValueKey('bb-aarti')));
    final b = t.getRect(find.byKey(const ValueKey('bb-books')));
    expect(a.width, closeTo(a.height, 1));
    expect(b.width, closeTo(b.height, 1));
    await t.tap(find.byKey(const ValueKey('bb-aarti')));
    await settle(t);
    for (final x in kAartis) {
      expect(find.byKey(ValueKey('aarti-${x.id}')), findsOneWidget);
    }
    await t.pageBack();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('bb-books')));
    await settle(t);
    expect(find.byKey(ValueKey('book-open-${kGurujiBooks.first.file}')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
