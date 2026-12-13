import 'dart:io';
import 'package:material_ui/material_ui.dart';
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
    expect(kAartis.map((a) => a.id), ['manglacharan', 'nitya_niyam', 'asur_nikandan', 'sandhya_aarti']);
    expect({for (final a in kAartis) a.id: a.title}['manglacharan'], 'मंगलाचरण');
    expect({for (final a in kAartis) a.id: a.title}['nitya_niyam'], 'नित्य नियम');
    expect({for (final a in kAartis) a.id: a.title}['asur_nikandan'], 'असुर निकंदन रमैणी');
    expect({for (final a in kAartis) a.id: a.title}['sandhya_aarti'], 'संध्या आरती');
    expect(kAartis.first.asset, kManglacharanAsset);
    expect(File(kManglacharanAsset).existsSync(), isTrue);
    expect(File(kManglacharanAsset).lengthSync(), lessThan(15 * 1024 * 1024));
    expect(File(kManglacharanAsset).lengthSync(), greaterThan(500 * 1024));
    expect(kAartiStreamUrl['nitya_niyam'], contains('jagatgururampalji.org'));
    expect(kAartiStreamUrl['asur_nikandan'], contains('Asurnikandanrameni.mp3'));
    expect(kAartiStreamUrl['sandhya_aarti'], contains('Sandhyaaarti.mp3'));
    expect(aartiVideo('nitya_niyam'), MediaManifest.I.videoFor('aarti', target: 'nitya_niyam'));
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
    await t.tap(find.byKey(const ValueKey('aarti-manglacharan')));
    await settle(t);
    expect(find.byType(AartiPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('aarti-art')), findsOneWidget);
    expect(find.byKey(const ValueKey('aarti-play')), findsOneWidget);
    expect(find.byKey(const ValueKey('aarti-seek')), findsOneWidget);
    expect(find.text('मंगलाचरण'), findsWidgets);
    expect(find.text('Now Playing'), findsOneWidget);
    expect(find.text('संत रामपाल जी महाराज'), findsWidgets);
    expect(find.byKey(const ValueKey('aarti-back')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('aarti-back')));
    await settle(t);
    expect(find.byType(AartiPlayerPage), findsNothing);
    expect(find.byKey(const ValueKey('aarti-mini')), findsOneWidget);
    expect(find.byKey(const ValueKey('aarti-mini-close')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('aarti-mini-close')));
    await settle(t);
    expect(find.byKey(const ValueKey('aarti-mini')), findsNothing);
    expect(find.byKey(const ValueKey('aarti-mini-close')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(t.takeException(), isNull);
    // restore app for the books half of this test
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
    AppNav.I.toggleMenu();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('nav-flower-2')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('bb-aarti')));
    await settle(t);
    // Dec 13: the aarti list is inside the shell (default masthead); Back returns to भक्ति बोध.
    expect(find.byKey(const ValueKey('page-bhakti-aarti')), findsOneWidget);
    AppNav.I.back();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('bb-books')));
    await settle(t);
    expect(find.byKey(ValueKey('book-open-${kGurujiBooks.first.file}')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('ebook covers open the in-app reader with eBook-app chrome', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final book = kGurujiBooks.first;
    expect(kGurujiCoverAsset.containsKey('gyan_ganga_hindi.pdf'), isTrue);
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Navigator.of(c).push(MaterialPageRoute(
            builder: (_) => EbookReaderPage(key: const ValueKey('ebook-reader-test'), book: book, pdfPath: '/tmp/no.pdf', playOpen: false),
          ));
        });
        return const SizedBox.shrink();
      }),
    ));
    await t.pumpAndSettle();
    expect(find.byType(EbookReaderPage), findsOneWidget);
    expect(find.text('Page 1 of 4'), findsOneWidget);
    expect(find.byKey(const ValueKey('ebook-slider')), findsOneWidget);
    expect(find.byKey(const ValueKey('ebook-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('ebook-page')), findsOneWidget);
    expect(find.byTooltip('Go to page'), findsOneWidget);
    expect(find.byTooltip('Close book'), findsOneWidget);
    await t.tap(find.byTooltip('Next page'));
    await t.pumpAndSettle();
    expect(find.text('Page 2 of 4'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ebook-close')));
    await t.pumpAndSettle();
    expect(find.byType(EbookReaderPage), findsNothing);
    expect(t.takeException(), isNull);
  });
}
