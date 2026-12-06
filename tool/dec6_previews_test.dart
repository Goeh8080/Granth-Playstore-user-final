// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/admin_media.dart';
import 'package:granthprabandhan/services/content_manifest.dart';
import 'package:granthprabandhan/services/pdf_builder.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/state/ui_prefs.dart';

import '../test/helpers.dart';
import '../test/links_grid_test.dart' show settle;
import '../test/pdf_render_test.dart' show loadFonts;


Future<void> loadIconFonts() async {
  const candidates = [
    '/home/box/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/home/box/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.ttf',
  ];
  for (final path in candidates) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final l = FontLoader('MaterialIcons');
    l.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
    await l.load();
    return;
  }
}

const _out = '/workspace/refs/dec6';

Future<void> _save(GlobalKey key, String name, {double pr = 2.5}) async {
  final ro = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await ro.toImage(pixelRatio: pr);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  Directory(_out).createSync(recursive: true);
  File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  img.dispose();
}

Future<void> _precache(WidgetTester t) async {
  final ctx = t.element(find.byType(GranthApp));
  final paths = <String>[
    kBundledCounterHero,
    kBundledCounterCorner,
    for (final d in kBundledCounterDeities) d.asset,
  ];
  for (final a in paths) {
    await precacheImage(AssetImage(a), ctx);
  }
}

void main() {
  setUp(setUpApp);

  testWidgets('Dec 6 previews: Counter, Topic tab, Vishay Suchi', (t) async {
    await t.runAsync(() async { await loadFonts(); await loadIconFonts(); });
    final key = GlobalKey();
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    ContentManifest.I.debugSet(
      const ParsedContent(hasCounter: true, counterTheme: 'dark'),
    );
    UiPrefs.I.taskbar = true;
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const GranthApp(splash: false, links: false),
      ),
    );
    await settle(t, 12);
    await t.runAsync(() => _precache(t));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));

    AppNav.I.go('#/dashboard');
    await settle(t, 8);
    await t.tap(find.byKey(const ValueKey('mast-counter')));
    await settle(t, 16);
    await t.runAsync(() => _precache(t));
    await t.pump();
    // _CfgImg uses ResizeImage (cacheWidth/cacheHeight), a different cache
    // key than a plain AssetImage, so give those decodes time to finish.
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('counter-page')), findsOneWidget);
    expect(t.any(find.byType(Image)), isTrue);
    await t.runAsync(() => _save(key, 'preview_counter'));

    await t.binding.handlePopRoute();
    await settle(t, 8);
    AppNav.I.go('#/topics');
    await settle(t, 16);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Topics'), findsWidgets);
    await t.runAsync(() => _save(key, 'preview_topics'));

    final rows = [
      for (var i = 0; i < 8; i++)
        PdfContentsRow(
          'प्रमाण ${i + 1}',
          'विषय ${(i % 3) + 1}',
          'विवरण ${i + 1} — विषय सूची पेज संख्या ${i + 3}) से मेल खाती है।',
          i + 3,
        ),
    ];
    final page = await t.runAsync(() => debugContentsPage(rows));
    expect(page, isNotNull);
    final rgba = page!.rgba;
    await t.runAsync(() async {
      final c = Completer<void>();
      late ui.Image img;
      ui.decodeImageFromPixels(rgba, page.w, page.h, ui.PixelFormat.rgba8888, (
        im,
      ) {
        img = im;
        c.complete();
      });
      await c.future;
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_out/preview_vishay_suchi.png',
      ).writeAsBytesSync(data!.buffer.asUint8List());
      img.dispose();
    });
    expect(File('$_out/preview_counter.png').existsSync(), isTrue);
    expect(File('$_out/preview_topics.png').existsSync(), isTrue);
    expect(File('$_out/preview_vishay_suchi.png').existsSync(), isTrue);
  });
}
