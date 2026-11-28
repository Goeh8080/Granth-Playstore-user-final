import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/screens/splash_screen.dart';

/// CP2: the 4 s intro clip after the native splash — full screen, cover, tap to skip.
void main() {
  Widget app() => const MaterialApp(
        home: AnimatedSplash(
          video: kSplashIntroVideo,
          poster: kSplashIntroPoster,
          duration: Duration(milliseconds: 4000),
          maxWait: Duration(milliseconds: 4000),
          hardLimit: Duration(milliseconds: 6500),
          child: Text('home'),
        ),
      );

  test('intro clip and poster are bundled (assets/brand/ is declared)', () {
    expect(File(kSplashIntroVideo).lengthSync(), greaterThan(100000));
    expect(File(kSplashIntroVideo).lengthSync(), lessThan(1500000), reason: 'small APK cost');
    expect(File(kSplashIntroPoster).existsSync(), isTrue);
    final pub = File('pubspec.yaml').readAsStringSync();
    expect(pub, contains('- assets/brand/video/'));
    expect(pub, contains('- assets/brand/'));
    expect(pub, contains('version: 1.0.0+2'));
  });

  testWidgets('plays ~4 s full screen (cover), then hands over to the app', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(AnimatedSplash.overlayKey), findsOneWidget);
    final poster = find.byWidgetPredicate((w) => w is Image && w.fit == BoxFit.cover);
    expect(poster, findsOneWidget);
    expect(t.getSize(poster), const Size(412, 892), reason: 'full screen');
    // No mala-card title on the clip intro.
    expect(find.text('ग्रंथ प्रबंधन'), findsNothing);
    await t.pump(const Duration(milliseconds: 3500));
    expect(find.byKey(AnimatedSplash.overlayKey), findsOneWidget, reason: 'still playing at 3.6 s');
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(AnimatedSplash.overlayKey), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a tap skips the intro straight to the app', (t) async {
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byKey(const ValueKey('splash-intro')));
    for (var i = 0; i < 7; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(AnimatedSplash.overlayKey), findsNothing);
    expect(find.text('home'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
    expect(t.takeException(), isNull);
  });
}
