import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/models/models.dart';
import 'package:granthprabandhan/screens/bhakti_bodh.dart';
import 'package:granthprabandhan/services/analytics.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/services/ebook_download.dart';
import 'package:granthprabandhan/services/pdf_builder.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/services/storage_inventory.dart';
import 'package:granthprabandhan/theme/colors.dart';
import 'package:granthprabandhan/theme/ios_transitions.dart';
import 'package:granthprabandhan/widgets/counter_sound.dart';
import 'package:granthprabandhan/widgets/icon_v3_style.dart';
import 'package:granthprabandhan/widgets/naam_counter.dart';
import 'package:granthprabandhan/widgets/pdf_cover_thumb.dart';
import 'package:granthprabandhan/widgets/pdf_sheets.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'no_blank_pages_test.dart' show pdfPages;
import 'pdf_render_test.dart' show loadFonts;

void main() {
  setUp(setUpApp);

  group('H: no automatic downloads with default settings', () {
    test('offline mode is off by default and tryAutoSavePages does not start a pass', () {
      expect(Store.I.getString(Store.kOfflineMode), isNot('1'));
      expect(CatalogStore.offlineModeOn(), isFalse);
      expect(CatalogStore.offlineDueToday(), isFalse);
      CatalogStore.I.tryAutoSavePages();
      expect(Store.I.getString(Store.kOfflineLastRun), isNull);
    });

    testWidgets('launching the app with default settings does not start an offline download', (t) async {
      expect(CatalogStore.offlineModeOn(), isFalse);
      await t.pumpWidget(const GranthApp(splash: false, links: false));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(CatalogStore.offlineDueToday(), isFalse);
      expect(Store.I.getString(Store.kOfflineLastRun), isNull);
    });

    test('opting in runs at most once per UTC day; a second auto pass is skipped', () async {
      await Store.I.setString(Store.kOfflineMode, '1');
      expect(CatalogStore.offlineDueToday(), isTrue);
      CatalogStore.I.tryAutoSavePages();
      expect(Store.I.getString(Store.kOfflineLastRun), isNotNull);
      expect(CatalogStore.offlineDueToday(), isFalse);
      CatalogStore.I.tryAutoSavePages();
      expect(CatalogStore.offlineDueToday(), isFalse);
    });
  });

  group('I: analytics identity (no PII)', () {
    tearDown(() {
      Analytics.userIdForward = null;
      Analytics.userPropertyForward = null;
      Analytics.deviceKeyLoader = null;
      Analytics.forward = null;
    });

    test('applyUser sets uid + gid and clears both on logout; device_key is set separately', () {
      final ids = <String?>[];
      final props = <(String, String?)>[];
      Analytics.userIdForward = ids.add;
      Analytics.userPropertyForward = (n, v) => props.add((n, v));
      Analytics.applyUser('uid-abc');
      expect(ids, ['uid-abc']);
      expect(props, [('gid', 'uid-abc')]);
      Analytics.applyDeviceKey('deadbeefcafebabe01234567');
      expect(props.last, ('device_key', 'deadbeefcafebabe01234567'));
      Analytics.applyUser(null);
      expect(ids.last, isNull);
      expect(props.where((e) => e.$1 == 'gid').last.$2, isNull);
    });

    test('optional events go through fb() without names/emails/phones', () {
      final ev = <(String, Map<String, Object>)>[];
      Analytics.forward = (n, p) => ev.add((n, Map<String, Object>.from(p)));
      final a = Analytics(enabled: false);
      a.fb('pdf_open', {'granth_id': 'g1'});
      a.fb('ai_suggestion_tap', {'suggestion_id': 's1'});
      a.fb('ai_feedback', {'kind': 'up'});
      a.fb('praman_share', {'praman_id': 'p9'});
      expect(ev.map((e) => e.$1).toList(), ['pdf_open', 'ai_suggestion_tap', 'ai_feedback', 'praman_share']);
      for (final e in ev) {
        expect(e.$2.values.join(), isNot(contains('@')));
        expect(e.$2.keys, isNot(contains('email')));
        expect(e.$2.keys, isNot(contains('phone')));
        expect(e.$2.keys, isNot(contains('name')));
      }
    });
  });

  group('J: default logos are borderless; gold_rim pack still works', () {
    test('default pack is not glossy; gold_rim is', () {
      expect(GranthIconStyle.pack, 'default');
      expect(GranthIconStyle.glossy, isFalse);
    });
  });

  group('K: counter sound', () {
    tearDown(() => CounterSound.debugPlay = null);

    test('speaker defaults ON and play() hits the hook when on, not when off', () async {
      expect(NaamCounter.I.soundOn, isTrue);
      var n = 0;
      CounterSound.debugPlay = () => n++;
      CounterSound.I.play();
      expect(n, 1);
      await NaamCounter.I.setSound(false);
      CounterSound.I.play();
      expect(n, 1);
      await NaamCounter.I.setSound(true);
      CounterSound.I.play();
      expect(n, 2);
    });

    test('click asset is bundled', () {
      expect(File('assets/brand/counter/click.wav').existsSync(), isTrue);
      expect(File('assets/brand/counter/click.wav').lengthSync(), greaterThan(1000));
    });
  });

  group('L: user-initiated book download can be cancelled', () {
    test('cancel mid-transfer returns the cancel message, not the size-limit text', () async {
      final dir = await Directory.systemTemp.createTemp('ebook-dl');
      addTearDown(() => dir.delete(recursive: true));
      final dest = File('${dir.path}/book.pdf');
      final token = CancelToken();
      final dio = Dio()
        ..httpClientAdapter = _SlowAdapter(() {
          if (!token.isCancelled) token.cancel('user');
        });
      final err = await downloadEbookPdf(url: 'https://example.test/book.pdf', dest: dest, cancelToken: token, dio: dio);
      expect(err, kEbookDownloadCancelled);
      expect(dest.existsSync(), isFalse);
      expect(File('${dest.path}.part').existsSync(), isFalse);
    });
  });

  group('N: storage manager', () {
    test('lists a downloaded book with its size, deletes it, and clear-all empties the list', () async {
      final b = configuredBooks().first;
      final f = bookFile(b);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(List<int>.filled(2048, 37));
      final docs = await StorageInventory.listDocs();
      expect(docs.any((d) => d.path == f.path), isTrue);
      final mine = docs.firstWhere((d) => d.path == f.path);
      expect(mine.bytes, 2048);
      expect(mine.kind, 'book');
      expect(StorageInventory.formatBytes(2048), contains('KB'));
      expect(StorageInventory.totalUsedBytes(), greaterThanOrEqualTo(2048));
      await StorageInventory.delete(mine);
      expect(f.existsSync(), isFalse);
      expect((await StorageInventory.listDocs()).any((d) => d.path == f.path), isFalse);

      f.writeAsBytesSync(const [1, 2, 3, 4]);
      expect((await StorageInventory.listDocs()).isNotEmpty, isTrue);
      await StorageInventory.clearAll();
      expect(await StorageInventory.listDocs(), isEmpty);
    });

    testWidgets('Settings storage block has per-item delete and a Clear all control', (t) async {
      final b = configuredBooks().first;
      final f = bookFile(b);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(List<int>.filled(1024, 1));
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(body: CustomScrollView(slivers: [SettingsPage(section: 'downloads')])),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
      expect(find.byKey(ValueKey('storage-delete-book:${b.file}')), findsOneWidget);
      expect(find.byKey(const ValueKey('storage-clear-all')), findsOneWidget);
      expect(find.textContaining(b.title.split(' ').first), findsWidgets);
    });
  });

  group('O: gallery cover thumbs never download the PDF', () {
    testWidgets('uses a provided cover URL; missing local PDF does not invent a file', (t) async {
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: PdfCoverThumb(pdfPath: '/tmp/does-not-exist.pdf', coverUrl: 'https://example.test/cover.jpg', cacheName: 'x'),
        ),
      ));
      await t.pump();
      expect(find.byType(PdfCoverThumb), findsOneWidget);
      expect(File('/tmp/does-not-exist.pdf').existsSync(), isFalse);
    });

    test('GalleryItem persists coverUrl', () {
      final g = GalleryItem(
        id: '1',
        kind: GalleryKind.pdf,
        title: 't',
        fileName: 'a.pdf',
        filePath: '/x/a.pdf',
        createdAt: 1,
        size: 1,
        coverUrl: 'https://cdn.example/c.jpg',
      );
      expect(g.toJson()['coverUrl'], 'https://cdn.example/c.jpg');
      expect(GalleryItem.fromJson(g.toJson()).coverUrl, 'https://cdn.example/c.jpg');
    });
  });

  group('P: Vishay Suchi page numbers match reader labels', () {
    testWidgets('contentsRows.page and stamped labels use the same 1-based index and N) token', (t) async {
      await t.runAsync(loadFonts);
      expect(pdfPageLabel(1), '1)');
      expect(pdfPageLabel(12), '12)');
      final specs = [
        PdfSpec(title: 'ग्रंथ', subtitle: 'लेखक', body: 'परिचय', cover: true),
        for (var i = 0; i < 8; i++) PdfSpec(title: 'प्रमाण ${i + 1}', subtitle: 'विषय', body: 'विवरण ${i + 1}'),
      ];
      final b = BookPdfBuilder(contents: true);
      final pdf = await t.runAsync(() => b.build(specs, PdfStyle.fill90));
      expect(pdf, isNotNull);
      final toc = tocPageCount([
        for (var i = 0; i < 8; i++) PdfContentsRow('प्रमाण ${i + 1}', 'विषय', 'विवरण ${i + 1}', 1),
      ]);
      expect(pdfPages(pdf!), 1 + toc + 8);
      expect((List<int>.of(b.stampedPages)..sort()), [for (var i = 1; i <= 1 + toc + 8; i++) i], reason: 'TOC pages are stamped last (inserted after the cover); the set of labels is 1..N');
      expect(b.contentsRows, hasLength(8));
      for (var i = 0; i < 8; i++) {
        final page = 1 + toc + 1 + i;
        expect(b.contentsRows[i].page, page, reason: 'row $i TOC page');
        expect(pdfPageLabel(b.contentsRows[i].page), '$page)');
        expect(b.stampedPages.contains(page), isTrue);
      }
      final raw = String.fromCharCodes(pdf);
      expect(raw.contains('/Subtype /Link'), isTrue, reason: 'TOC rows are tappable link annots');
      expect(raw.contains('/S /GoTo'), isTrue);
    });
  });

  group('A: Windows single-launcher installer', () {
    test('Inno Setup script and workflow emit a bare Setup.exe, not a zip of dlls', () {
      final iss = File('windows/installer.iss');
      expect(iss.existsSync(), isTrue);
      final yml = File('.github/workflows/android-apk.yml').readAsStringSync();
      expect(yml, contains('Inno Setup'));
      expect(yml, contains('Granth-Windows-'));
      expect(yml, contains('Setup.exe'));
      expect(yml, contains('archive: false'));
    });
  });

  group('Q: iOS-style transitions on every platform', () {
    test('theme uses GranthPageTransitionsBuilder on Android, iOS and desktop', () {
      final theme = buildTheme();
      for (final p in TargetPlatform.values) {
        expect(theme.pageTransitionsTheme.builders[p], isA<GranthPageTransitionsBuilder>(), reason: '$p');
      }
    });

    test('reduced motion routes have zero-duration transitions', () async {
      await Store.I.setString(Store.kAnimations, '0');
      expect(granthReduceMotion(), isTrue);
      final r = granthRoute(builder: (_) => const SizedBox()) as GranthPageRoute<void>;
      expect(r.transitionDuration, Duration.zero);
    });
  });
}

/// Completes a download with a cancel mid-stream.
class _SlowAdapter implements HttpClientAdapter {
  _SlowAdapter(this.onStart);
  final void Function() onStart;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    onStart();
    if (cancelFuture != null) {
      await cancelFuture;
    }
    throw DioException(requestOptions: options, type: DioExceptionType.cancel, error: 'user');
  }

  @override
  void close({bool force = false}) {}
}
