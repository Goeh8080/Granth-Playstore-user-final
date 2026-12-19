// Dec 19 follow-ups: web books open inline (Google Docs viewer), Android reader bottom clearance,
// smaller age text above the profile slider, Windows Google sign-in loopback.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/firebase_bridge.dart';
import 'package:granthprabandhan/services/original_pdf.dart';
import 'package:granthprabandhan/services/windows_google_sign_in.dart';
import 'package:granthprabandhan/widgets/in_app_doc.dart';


void main() {
  // flutter_test blocks real HTTP (400); the loopback test needs real sockets.
  setUpAll(() => HttpOverrides.global = null);
  test('web: every direct PDF opens in the inline Google Docs viewer, archive.org in its embed reader', () {
    const pdf = 'https://www.jagatgururampalji.org/gyan_ganga_hindi.pdf';
    for (final mobile in [false, true]) {
      final u = webPdfFrameUrl(pdf, mobile: mobile);
      expect(u, 'https://docs.google.com/gview?embedded=1&url=${Uri.encodeComponent(pdf)}');
      expect(Uri.parse(u).host, 'docs.google.com');
    }
    expect(webPdfFrameUrl('https://archive.org/details/abc/page/n1'), 'https://archive.org/embed/abc');
  });

  test('Windows helper page ships with the web build and returns the token to loopback only', () {
    final html = File('web/desktop-login.html').readAsStringSync();
    expect(html, contains('127.0.0.1:'));
    expect(html, contains('signInWithPopup'));
    expect(html, contains('granth-management.firebaseapp.com'));
    expect(kDesktopLoginPage, startsWith('https://granth-management.web.app/'));
  });

  test('Windows loopback receives the Firebase ID token with the matching state', () async {
    late String opened;
    final tokenFuture = windowsGoogleIdToken(
      openBrowser: (url) async {
        opened = url;
        return true;
      },
      onUrl: (url) {
        final u = Uri.parse(url);
        final port = u.queryParameters['port']!;
        final state = u.queryParameters['state']!;
        () async {
          final c = HttpClient();
          // Wrong state is rejected and does not finish the sign-in.
          final bad = await (await c.getUrl(Uri.parse('http://127.0.0.1:$port/callback?state=wrong&id_token=evil'))).close();
          expect(bad.statusCode, HttpStatus.forbidden);
          await bad.drain<void>();
          final ok = await (await c.getUrl(Uri.parse('http://127.0.0.1:$port/callback?state=$state&id_token=tok-123'))).close();
          expect(ok.statusCode, HttpStatus.ok);
          await ok.drain<void>();
          c.close();
        }();
      },
    );
    expect(await tokenFuture, 'tok-123');
    expect(opened, startsWith(kDesktopLoginPage));
  });

  test('Windows loopback times out cleanly', () async {
    await expectLater(
      windowsGoogleIdToken(openBrowser: (_) async => true, timeout: const Duration(milliseconds: 300)),
      throwsA(isA<DesktopSignInCancelled>()),
    );
  });

  test('Windows sign-in path stores the account (debug browser step)', () async {
    final b = FirebaseBridge.I;
    b.debugWindowsSignIn = () async => 'tok';
    addTearDown(() => b.debugWindowsSignIn = null);
    expect(await b.signIn(), isNull);
    expect(b.signedIn, isTrue);
    await b.debugSetAccount(null);
  });

  testWidgets('Android Original PDF / document viewer stays above the gesture bar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(bottom: 48);
    t.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
      home: InAppDocPage(title: 'गीता', url: 'https://archive.org/embed/gita-x'),
    ));
    await t.pump();
    final pad = t.widget<Padding>(find.byKey(const ValueKey('in-app-doc-bottom-inset')));
    expect(pad.padding.resolve(TextDirection.ltr).bottom, 48 + kReaderBottomGap);
    final scaffold = t.getRect(find.byKey(const ValueKey('in-app-doc')));
    final body = t.getRect(find.descendant(of: find.byKey(const ValueKey('in-app-doc-bottom-inset')), matching: find.byType(Center)).first);
    expect(scaffold.bottom - body.bottom, 48 + kReaderBottomGap);
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android eBook / Original PDF reader keeps page and controls 16 px above the gesture bar', () {
    final src = File('lib/widgets/ebook_reader.dart').readAsStringSync();
    expect('MediaQuery.viewPaddingOf(context).bottom + (defaultTargetPlatform == TargetPlatform.android ? kReaderBottomGap : 0.0)'.allMatches(src).length, 2);
    expect(src, contains('minimum: EdgeInsets.only(bottom: defaultTargetPlatform == TargetPlatform.android ? kReaderBottomGap : 0.0)'));
    expect(kReaderBottomGap, inInclusiveRange(12, 20));
  });

}
