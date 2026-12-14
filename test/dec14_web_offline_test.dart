import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/services/content_manifest.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/services/web_offline.dart';
import 'package:granthprabandhan/widgets/aarti_player.dart';
import 'package:granthprabandhan/widgets/offline_card.dart';
import 'package:granthprabandhan/widgets/web_public_links.dart';

import 'helpers.dart';

String _read(String p) => File(p).readAsStringSync();

void main() {
  setUp(setUpApp);

  group('web offline rules (pure Dart)', () {
    test('quota → free bytes and low-space stop', () {
      expect(webFreeBytes(null, 100), isNull);
      expect(webFreeBytes(10, null), isNull);
      expect(webFreeBytes(10, 0), isNull);
      expect(webFreeBytes(30, 100), 70);
      expect(webFreeBytes(300, 100), 0);
      expect(webLowSpace(null, null), isFalse, reason: 'unknown quota never blocks');
      expect(webLowSpace(0, 1 << 30), isFalse);
      expect(webLowSpace((1 << 30) - (10 << 20), 1 << 30), isTrue);
    });

    test('saved pages come from the cache request URLs', () {
      String url(String p) => 'https://x.dev/web-proxy/$p';
      final have = webSavedPaths(['granths/a.jpg', 'uploads/b.jpg', 'uploads/c.jpg'], [url('granths/a.jpg'), url('uploads/c.jpg'), 'https://x.dev/other'], url);
      expect(have, {'granths/a.jpg', 'uploads/c.jpg'});
    });

    test('status line has the same states as Android', () {
      String st({bool on = true, bool running = false, bool checking = false, int done = 0, int total = 0, bool low = false, bool sup = true, int? usage, int? quota}) =>
          webOfflineStatus(on: on, running: running, checking: checking, done: done, total: total, lowSpace: low, supported: sup, usage: usage, quota: quota);
      expect(st(on: false), contains('एक बार यहाँ टैप करें'));
      expect(st(sup: false), contains('यह ब्राउज़र पेज सेव नहीं कर सकता'));
      expect(st(running: true, done: 12, total: 985), 'डाउनलोड हो रहा है… 12 / 985 पेज');
      expect(st(running: true, checking: true), 'सेव हुए पेज जाँचे जा रहे हैं…');
      expect(st(done: 985, total: 985, usage: 300 << 20), 'ऑफ़लाइन तैयार · 300.0 MB');
      expect(st(done: 10, total: 985, usage: 2048), 'आंशिक ऑफ़लाइन · 10 / 985 पेज · 2.0 KB');
      expect(st(low: true, usage: 90, quota: 100), startsWith('ब्राउज़र में जगह कम है'));
      expect(st(), 'ऑफ़लाइन चालू');
    });

    test('shell URLs: same-origin app files + Flutter engine only', () {
      final out = webShellUrls([
        'https://granth.wnmsolutions.com/main.dart.js',
        'https://granth.wnmsolutions.com/assets/fonts/MaterialIcons-Regular.otf',
        'https://granth.wnmsolutions.com/sw.js',
        'https://granth.wnmsolutions.com/api/index.php',
        'https://www.gstatic.com/flutter-canvaskit/abc/chromium/canvaskit.wasm',
        'https://fonts.gstatic.com/s/roboto/v1/x.woff2',
        'https://granth-admin.vedpuran8090.workers.dev/web-proxy/api/index.php',
        'https://www.gstatic.com/firebasejs/x.js',
      ], 'https://granth.wnmsolutions.com');
      expect(out, [
        'https://granth.wnmsolutions.com/main.dart.js',
        'https://granth.wnmsolutions.com/assets/fonts/MaterialIcons-Regular.otf',
        'https://www.gstatic.com/flutter-canvaskit/abc/chromium/canvaskit.wasm',
        'https://fonts.gstatic.com/s/roboto/v1/x.woff2',
      ]);
    });

    test('VM / Android stub stores nothing in a browser', () async {
      expect(WebOffline.supported, isFalse);
      expect(await WebOffline.savePage('https://x/y.jpg'), isFalse);
      expect(await WebOffline.savedUrls(), isEmpty);
      expect(await WebOffline.read('https://x/y.jpg'), isNull);
      final e = await WebOffline.estimate();
      expect(e.usage, isNull);
    });
  });

  group('service worker + hosting files', () {
    final sw = _read('web/sw.js');

    test('sw.js precaches the core files (incl. मंगलाचरण) and shares the media cache name', () {
      for (final f in kWebCoreFiles) {
        expect(sw, contains("'$f'"), reason: f);
      }
      expect(kWebCoreFiles, contains('assets/$kManglacharanAsset'));
      expect(sw, contains("const MEDIA = '$kWebMediaCache'"));
      expect(sw, contains("const BUILD = '__GRANTH_BUILD__'"));
      expect(sw, contains('Range'), reason: 'audio range requests are answered from the cache');
      expect(sw, contains('206'));
    });

    test('index.html registers sw.js and keeps its viewport (no zoom change)', () {
      final html = _read('web/index.html');
      expect(html, contains("navigator.serviceWorker.register('sw.js'"));
      expect(html, contains('<meta name="viewport" content="width=device-width, initial-scale=1.0">'));
      final boot = _read('web/flutter_bootstrap.js');
      expect(boot, contains('{{flutter_js}}'));
      expect(boot, isNot(contains('serviceWorkerSettings')), reason: "Flutter's worker must not replace sw.js");
    });

    test('.htaccess serves sw.js, static pages, .well-known and google*.html before the SPA rewrite', () {
      final h = _read('web/.htaccess');
      final spa = h.indexOf('RewriteRule ^ /index.html');
      expect(spa, greaterThan(0));
      for (final rule in [r'RewriteRule ^\.well-known/', r'RewriteRule ^sw\.js$', r'RewriteRule ^google', r'RewriteRule ^(about|privacy|terms)/']) {
        final i = h.indexOf(rule);
        expect(i, greaterThan(0), reason: rule);
        expect(i, lessThan(spa), reason: rule);
      }
      expect(h, contains(r'<FilesMatch "^sw\.js$">'));
    });

    test('firebase.json: sw.js no-cache, static page rewrites before the catch-all', () {
      final j = jsonDecode(_read('firebase.json')) as Map<String, dynamic>;
      final hosting = j['hosting'] as Map<String, dynamic>;
      final rewrites = (hosting['rewrites'] as List).cast<Map>();
      expect(rewrites.last['source'], '**');
      expect(rewrites.map((r) => r['source']), containsAll(['/about', '/privacy', '/terms']));
      final headers = (hosting['headers'] as List).cast<Map>();
      final swh = headers.firstWhere((h) => h['source'] == '/sw.js');
      expect(jsonEncode(swh), contains('no-cache'));
    });

    test('CI web job stamps the build into sw.js and checks the shipped files', () {
      final y = _read('.github/workflows/android-apk.yml');
      expect(y, contains('__GRANTH_BUILD__'));
      expect(y, contains('about/index.html'));
      expect(y, contains('assets/assets/brand/aarti/manglacharan.m4a'));
    });
  });

  group('public pages for Google OAuth branding', () {
    test('about page: exact name, purpose in Hindi + English, buttons, legal links, logo', () {
      final h = _read('web/about/index.html');
      expect(h, contains('<title>Granth-Prabandhan</title>'));
      expect(h, contains('<h1>Granth-Prabandhan</h1>'));
      expect(h, contains('href="/"'));
      expect(h, contains('https://play.google.com/store/apps/details?id=com.granth.app.user'));
      expect(h, contains('href="/privacy/"'));
      expect(h, contains('href="/terms/"'));
      expect(h, contains('Tatv AI'));
      expect(h, contains('तत्त्व AI'));
      expect(h, contains('WNM Solutions'));
      expect(h, isNot(contains('<script')), reason: 'readable without JavaScript');
      expect(File('web/about/logo.png').lengthSync(), File('assets/brand/app_logo.png').lengthSync());
    });

    test('privacy + terms pages: own URLs, contact, key sections; zoom allowed on all pages', () {
      final p = _read('web/privacy/index.html');
      for (final s in ['Google Sign-In', 'Firebase user ID', 'install ID', 'presence', 'Tatv AI', 'YouTube', 'not sell', 'no ads', 'Children', 'sadgranthpraman@gmail.com']) {
        expect(p, contains(s), reason: s);
      }
      final t = _read('web/terms/index.html');
      expect(t, contains('Terms of Use'));
      for (final f in ['web/about/index.html', 'web/privacy/index.html', 'web/terms/index.html']) {
        final h = _read(f);
        expect(h, contains('<meta name="viewport" content="width=device-width, initial-scale=1">'), reason: f);
        expect(h, isNot(contains('user-scalable')), reason: f);
        expect(h, isNot(contains('maximum-scale')), reason: f);
      }
    });

    testWidgets('About · Privacy · Terms links open the public pages', (t) async {
      final opened = <String>[];
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: WebPublicLinks(open: opened.add)))));
      expect(find.text('About'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('Terms'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('web-link-privacy')));
      await t.tap(find.byKey(const ValueKey('web-link-about')));
      await t.tap(find.byKey(const ValueKey('web-link-terms')));
      expect(opened.map((u) => Uri.parse(u).path).toList(), ['/privacy/', '/about/', '/terms/']);
      expect(webPublicUrl('/privacy/', Uri.parse('https://granth-management.web.app/open?id=1')), 'https://granth-management.web.app/privacy/');
      expect(webPublicUrl('/about/', Uri.parse('file:///x')), 'https://granth.wnmsolutions.com/about/');
    });
  });

  group('web offline card', () {
    Future<void> pump(WidgetTester t, {bool supported = true, Future<void> Function()? clear}) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WebOfflineCard(supported: supported, estimate: () async => (usage: 5 << 20, quota: 1 << 30), clear: clear),
          ),
        ),
      ));
      await t.pump();
    }

    testWidgets('off: invites the tap; keeps the Android keys', (t) async {
      await pump(t);
      expect(find.byKey(const ValueKey('set-offline-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('set-offline-start')), findsOneWidget);
      expect(find.byKey(const ValueKey('set-offline-off')), findsNothing);
      final status = t.widget<Text>(find.byKey(const ValueKey('set-offline-status'))).data!;
      expect(status, contains('ब्राउज़र में सेव होंगे'));
    });

    testWidgets('running: done / total पेज with a progress bar; ready: size; off clears', (t) async {
      await Store.I.setString(Store.kOfflineMode, '1');
      var cleared = 0;
      await pump(t, clear: () async => cleared++);
      CatalogStore.I.images = const ImageProgress(3, 10, true);
      await t.pump();
      expect(t.widget<Text>(find.byKey(const ValueKey('set-offline-status'))).data, 'डाउनलोड हो रहा है… 3 / 10 पेज');
      expect(find.byKey(const ValueKey('set-offline-progress')), findsOneWidget);
      expect(find.byKey(const ValueKey('set-offline-cancel')), findsOneWidget);
      CatalogStore.I.images = const ImageProgress(10, 10, false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 10));
      expect(t.widget<Text>(find.byKey(const ValueKey('set-offline-status'))).data, 'ऑफ़लाइन तैयार · 5.0 MB');
      await t.tap(find.byKey(const ValueKey('set-offline-off')));
      await t.pump();
      await t.pump();
      expect(cleared, 1);
      expect(CatalogStore.offlineModeOn(), isFalse);
    });

    testWidgets('a browser without Cache Storage says so', (t) async {
      await Store.I.setString(Store.kOfflineMode, '1');
      await pump(t, supported: false);
      expect(t.widget<Text>(find.byKey(const ValueKey('set-offline-status'))).data, contains('यह ब्राउज़र पेज सेव नहीं कर सकता'));
    });
  });

  group('मंगलाचरण is built in (Android + web)', () {
    test('bundled by default, plays from the asset', () {
      final m = configuredAartis().firstWhere((a) => a.id == 'manglacharan');
      expect(m.asset, kManglacharanAsset);
      final src = aartiSource(m);
      expect(src.kind, AartiSourceKind.asset);
      expect(src.value, kManglacharanAsset);
      expect(File(kManglacharanAsset).lengthSync(), greaterThan(500 * 1024));
      expect(_read('pubspec.yaml'), contains('- assets/brand/aarti/'));
    });

    test('an admin stream URL on the slot never replaces the bundled file', () {
      final p = parseContentManifest({
        'schema': 1,
        'revision': 3,
        'sections': {
          'aarti': {
            'items': [
              {'id': 'manglacharan', 'title': 'मंगलाचरण', 'stream_url': 'https://example.com/m.mp3'},
            ],
          },
        },
      });
      ContentManifest.I.debugSet(p!);
      final m = configuredAartis().firstWhere((a) => a.id == 'manglacharan');
      expect(m.asset, kManglacharanAsset);
      expect(aartiSource(m).kind, AartiSourceKind.asset);
    });

    test('only an explicit admin override (media video) switches to the network', () {
      final m = configuredAartis().firstWhere((a) => a.id == 'manglacharan');
      final src = aartiSource(m, overrideUrl: 'https://cdn.example.com/m.mp4');
      expect(src.kind, AartiSourceKind.network);
      expect(aartiSource(m, overrideUrl: '').kind, AartiSourceKind.asset);
      const streamOnly = Aarti('x', 'x', '', streamUrl: 'https://example.com/x.mp3');
      expect(aartiSource(streamOnly).kind, AartiSourceKind.network);
      expect(aartiSource(const Aarti('y', 'y', '')).kind, AartiSourceKind.none);
    });
  });
}
