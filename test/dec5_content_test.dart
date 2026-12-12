import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/admin_media.dart';
import 'package:granthprabandhan/services/api.dart';
import 'package:granthprabandhan/services/content_manifest.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/aarti_player.dart';
import 'package:granthprabandhan/widgets/icon_v3_style.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

void main() {
  setUp(() async {
    await setUpApp();
  });

  Future<void> boot(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
  }

  test('empty manifest uses bundled aarti slots, shiny fallback, system counter, no player image', () {
    final p = parseContentManifest({'schema': 1, 'revision': 1, 'sections': {}});
    expect(p, isNotNull);
    expect(p!.hasAarti, isFalse);
    expect(p.hasLogo, isFalse);
    expect(p.logoMode, 'shiny');
    expect(p.logoPack, 'default');
    expect(p.counterTheme, 'system');
    expect(p.playerImage, isNull);
    expect(p.books, isEmpty);
    expect(p.granthPdfs, isEmpty);
    expect(configuredAartis().map((a) => a.id).toList(), kAartiSlotIds);
  });

  test('aarti slots override by official id; empty slot stays bundled', () {
    final p = parseContentManifest({
      'schema': 1,
      'revision': 2,
      'sections': {
        'aarti': {
          'items': [
            {'id': 'nitya_niyam', 'title': 'नित्य नियम (admin)', 'stream_url': 'https://example.com/nitya.mp3', 'youtube_url': 'https://www.youtube.com/watch?v=PioAYDK880A'},
            {'id': 'manglacharan'}, // empty → omitted, bundled stays
          ],
        },
      },
    });
    expect(p!.hasAarti, isTrue);
    ContentManifest.I.debugSet(p);
    final list = configuredAartis();
    expect(list.map((a) => a.id).toList(), kAartiSlotIds);
    expect(list.firstWhere((a) => a.id == 'nitya_niyam').title, 'नित्य नियम (admin)');
    expect(list.firstWhere((a) => a.id == 'nitya_niyam').streamUrl, 'https://example.com/nitya.mp3');
    expect(list.firstWhere((a) => a.id == 'manglacharan').title, 'मंगलाचरण');
    expect(list.firstWhere((a) => a.id == 'manglacharan').asset, kManglacharanAsset);
  });

  test('legacy morning/noon/evening ids map onto official slots', () {
    expect(canonAartiId('morning'), 'nitya_niyam');
    expect(canonAartiId('noon'), 'asur_nikandan');
    expect(canonAartiId('evening'), 'sandhya_aarti');
    final p = parseContentManifest({
      'schema': 1,
      'sections': {
        'aarti': {
          'items': [
            {'id': 'morning', 'title': 'legacy', 'stream_url': 'https://example.com/old.mp3'},
          ],
        },
      },
    });
    ContentManifest.I.debugSet(p!);
    final a = configuredAartis().firstWhere((x) => x.id == 'nitya_niyam');
    expect(a.title, 'legacy');
    expect(a.streamUrl, 'https://example.com/old.mp3');
  });

  test('bhakti books {id,title,pdf,cover} and granth_pdfs; player_image optional', () {
    final p = parseContentManifest({
      'schema': 1,
      'sections': {
        'bhakti_bodh': {
          'items': [
            {'id': 'bb1', 'title': 'अतिरिक्त भजन', 'order': 0, 'audio': {'id': 'f1', 'url': 'https://example.com/content/file/bhakti_bodh/f1.mp3', 'mime': 'audio/mpeg'}},
          ],
          'books': [
            {'id': 'gyan', 'title': 'ज्ञान गंगा', 'pdf': 'https://example.com/gyan.pdf', 'cover': 'https://example.com/gyan.jpg'},
          ],
          'settings': {'player_image': null},
        },
        'granth_pdfs': {
          'items': [
            {'id': 'g1', 'title': 'कबीर सागर', 'text': 'desc', 'order': 0, 'pdf': {'id': 'p1', 'url': 'https://example.com/ks.pdf', 'mime': 'application/pdf'}},
          ],
        },
        'logo': {
          'settings': {'mode': 'normal', 'pack': 'gold_rim'},
        },
        'counter_images': {
          'settings': {'theme_mode': 'dark'},
          'items': [
            {'id': 'hero', 'title': 'hero', 'order': 0, 'image': {'id': 'h', 'url': 'https://example.com/hero.png', 'mime': 'image/png'}},
          ],
        },
      },
    });
    expect(p, isNotNull);
    expect(p!.books.single.title, 'ज्ञान गंगा');
    expect(p.books.single.url, 'https://example.com/gyan.pdf');
    expect(p.books.single.cover, 'https://example.com/gyan.jpg');
    expect(p.granthPdfs.single.title, 'कबीर सागर');
    expect(p.playerImage, isNull);
    expect(p.logoPack, 'gold_rim');
    expect(p.logoShiny, isTrue); // logo.mode is ignored; shine is always on
    expect(p.counterTheme, 'dark');
    expect(p.counterItems.first.image!.url, 'https://example.com/hero.png');
    ContentManifest.I.debugSet(p);
    expect(ContentManifest.I.logoShiny, isTrue);
    expect(GranthIconStyle.shimmerEnabled, isTrue);
    expect(GranthIconStyle.pack, 'gold_rim');
    expect(ContentManifest.I.playerImageUrl, isNull);
    expect(configuredAartis().any((a) => a.id == 'bb1' && a.streamUrl == 'https://example.com/content/file/bhakti_bodh/f1.mp3'), isTrue);
  });

  test('legacy config.json logo/counter keys fill only when the manifest section is missing', () {
    ContentManifest.I.debugReset();
    ContentManifest.I.applyLegacy(logoMode: 'normal', logoPack: 'gold_rim', counter: const CounterCfg(theme: 'light'));
    expect(ContentManifest.I.current.logoPack, 'gold_rim');
    expect(ContentManifest.I.logoShiny, isTrue);
    expect(ContentManifest.I.counterTheme, 'light');
    // A live logo section wins over legacy keys (pack only; mode is ignored).
    ContentManifest.I.debugSet(const ParsedContent(hasLogo: true, logoPack: 'default', hasCounter: true, counterTheme: 'dark'));
    ContentManifest.I.applyLegacy(logoMode: 'normal', logoPack: 'gold_rim', counter: const CounterCfg(theme: 'light'));
    expect(ContentManifest.I.current.logoPack, 'default');
    expect(ContentManifest.I.logoShiny, isTrue);
    expect(ContentManifest.I.counterTheme, 'dark');
  });

  test('sections.logo.settings.pack wins; sections.logo.pack is fallback; missing is default', () {
    final gold = parseContentManifest({
      'schema': 1,
      'sections': {
        'logo': {'pack': 'gold_rim', 'settings': {'mode': 'normal'}},
      },
    })!;
    expect(gold.logoPack, 'gold_rim');
    expect(gold.logoShiny, isTrue);
    final viaSettings = parseContentManifest({
      'schema': 1,
      'sections': {
        'logo': {'pack': 'default', 'settings': {'pack': 'gold_rim', 'mode': 'normal'}},
      },
    })!;
    expect(viaSettings.logoPack, 'gold_rim');
    final missing = parseContentManifest({'schema': 1, 'sections': {'logo': {}}})!;
    expect(missing.hasLogo, isTrue);
    expect(missing.logoPack, 'default');
    expect(missing.logoShiny, isTrue);
  });

  test('gold_rim pack is bundled for the sheet keys when pack_icons is empty', () {
    for (final k in kBundledGoldRimKeys) {
      final path = bundledGoldRimAsset(k);
      expect(path, 'assets/brand/logo_pack/gold_rim/$k.png');
      expect(File(path!).existsSync(), isTrue, reason: 'missing bundled $k');
    }
    expect(bundledGoldRimAsset('books'), 'assets/brand/logo_pack/gold_rim/ved.png');
    expect(bundledGoldRimAsset('jain'), isNull);
    expect(bundledGoldRimAsset('kabir'), isNull);
    final p = parseContentManifest({
      'schema': 1,
      'sections': {
        'logo': {'settings': {'pack': 'gold_rim'}, 'pack_icons': []},
      },
    })!;
    expect(p.logoPack, 'gold_rim');
    expect(p.packIcons, isEmpty);
    ContentManifest.I.debugSet(p);
    expect(ContentManifest.I.logoFor(iconKey: 'om').image, 'assets/brand/logo_pack/gold_rim/om.png');
    ContentManifest.I.debugReset();
  });

  test('bundled app share URL is the closed-testing link', () {
    expect(kDefaultAppShareUrl, 'https://play.google.com/apps/testing/com.granth.app.user');
  });

  testWidgets('drawer has ग्रंथों की PDF under भक्ति बोध', (t) async {
    await boot(t);
    AppNav.I.toggleMenu();
    await settle(t);
    final bodh = t.getRect(find.byKey(const ValueKey('nav-flower-2')));
    final pdfs = t.getRect(find.byKey(const ValueKey('nav-file-text')));
    expect(pdfs.top, greaterThan(bodh.bottom - 2));
    expect(find.text('ग्रंथों की PDF'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('nav-file-text')));
    await settle(t);
    expect(find.text('ग्रंथों की PDF'), findsWidgets);
    // sample catalog granth 11 has a PDF URL
    expect(find.text('कबीर सागर'), findsWidgets);
    expect(find.text('PDF खोलें'), findsOneWidget);
  });

  testWidgets('Granth tab shows Original PDF and हाईलाइट PDF', (t) async {
    await boot(t);
    AppNav.I.go('#/granths?all=1');
    await settle(t);
    expect(find.text('Original PDF'), findsWidgets);
    expect(find.text('हाईलाइट PDF'), findsWidgets);
  });

  testWidgets('aarti player has no default Guruji photograph', (t) async {
    await boot(t);
    AppNav.I.toggleMenu();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('nav-flower-2')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('bb-aarti')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('aarti-manglacharan')));
    await settle(t);
    expect(find.byKey(const ValueKey('aarti-art')), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.contains('guruji_face')), findsNothing);
  });
}
