import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/screens/login_screen.dart';
import 'package:granthprabandhan/services/analytics.dart';
import 'package:granthprabandhan/services/feedback.dart';
import 'package:granthprabandhan/services/firebase_bridge.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/services/support.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/state/ui_prefs.dart';
import 'package:granthprabandhan/widgets/naam_counter.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

const iid = 'c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1';

class _Seq implements HttpClientAdapter {
  _Seq(this.replies);
  final List<(int, Map<String, dynamic>)> replies;
  final calls = <String>[];
  final bodies = <Object?>[];
  int i = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    Object? body;
    if (s != null) {
      final b = <int>[];
      await for (final x in s) {
        b.addAll(x);
      }
      body = jsonDecode(utf8.decode(b));
    }
    calls.add('${o.method} ${o.uri.path}');
    bodies.add(body);
    final r = i < replies.length ? replies[i++] : replies.last;
    return ResponseBody.fromString(
      jsonEncode(r.$2),
      r.$1,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Seq server;
  String? lastUid;
  final props = <String, String?>{};
  var resets = 0;
  void Function(String, Map<String, Object>)? prevForward;
  void Function(String?)? prevUid;
  void Function(String, String?)? prevProp;
  void Function()? prevReset;
  Future<String?> Function()? prevInst;

  setUp(() async {
    await setUpApp();
    server = _Seq([
      (200, {'ok': true}),
    ]);
    final dio = Dio(
      BaseOptions(
        responseType: ResponseType.plain,
        validateStatus: (s) => s != null && s < 600,
      ),
    )..httpClientAdapter = server;
    SupportService.I = SupportService(
      dio: dio,
      base: 'https://h.example',
      iid: () => iid,
      enabled: true,
    );
    prevForward = Analytics.forward;
    prevUid = Analytics.userIdForward;
    prevProp = Analytics.userPropertyForward;
    prevReset = Analytics.resetForward;
    prevInst = Analytics.appInstanceIdLoader;
    lastUid = 'pending';
    props.clear();
    resets = 0;
    Analytics.userIdForward = (u) => lastUid = u;
    Analytics.userPropertyForward = (n, v) => props[n] = v;
    Analytics.resetForward = () => resets++;
    final fb = FirebaseBridge.I;
    fb.debugDeleteStep = (_) async {};
    fb.debugIdToken = 'tok';
    fb.debugAppInstanceId = () async => 'ga4-inst';
    fb.debugLastSignInAt = DateTime.now();
    await fb.debugSetAccount(
      const AccountInfo(email: 'a@gmail.com', name: 'A'),
    );
  });

  tearDown(() async {
    final fb = FirebaseBridge.I;
    fb.debugDeleteStep = null;
    fb.debugDeleteCalls.clear();
    fb.debugLastSignInAt = null;
    fb.debugAppInstanceId = null;
    Analytics.forward = prevForward;
    Analytics.userIdForward = prevUid;
    Analytics.userPropertyForward = prevProp;
    Analytics.resetForward = prevReset;
    Analytics.appInstanceIdLoader = prevInst;
    LoginGate.enabled = false;
    await fb.debugSetAccount(null);
  });

  Future<void> seedLocal() async {
    await Store.I.setString(Store.kLoginSeen, '1');
    await Store.I.setString('user-cache-name', 'A');
    await Store.I.setString(FeedbackClient.kDraftKey, '{"text":"draft"}');
    await Store.I.setInt(NaamCounter.kKey, 9);
    if (Store.I.ready) {
      await File('${Store.I.imagesDir}/page.jpg').writeAsBytes([1, 2, 3, 4]);
      await File('${Store.I.galleryDir}/book.pdf').writeAsBytes([5, 6, 7]);
    }
  }

  test(
    '200 signs out, clears analytics identity, wipes local data, and a second tap does not crash',
    () async {
      final fb = FirebaseBridge.I;
      await seedLocal();
      expect(await fb.deleteAccount(), isNull);
      expect(fb.debugDeleteCalls, ['server', 'disconnect']);
      expect(server.bodies.single, {
        'install_id': iid,
        'id_token': 'tok',
        'app_instance_id': 'ga4-inst',
      });
      expect(fb.signedIn, isFalse);
      expect(LoginGate.seen, isFalse);
      expect(lastUid, isNull);
      expect(props['gid'], isNull);
      expect(props['device_key'], isNull);
      expect(resets, 1);
      expect(Store.I.getString('user-cache-name'), isNull);
      expect(Store.I.getString(FeedbackClient.kDraftKey), isNull);
      expect(NaamCounter.I.count, 0);
      expect(File('${Store.I.imagesDir}/page.jpg').existsSync(), isFalse);
      expect(File('${Store.I.galleryDir}/book.pdf').existsSync(), isFalse);
      expect(await fb.deleteAccount(), anything);
      expect(fb.signedIn, isFalse);
    },
  );

  test('401 recent_login_required re-auths once and then succeeds', () async {
    server = _Seq([
      (401, {'error': 'recent_login_required'}),
      (200, {'ok': true}),
    ]);
    final dio = Dio(
      BaseOptions(
        responseType: ResponseType.plain,
        validateStatus: (s) => s != null && s < 600,
      ),
    )..httpClientAdapter = server;
    SupportService.I = SupportService(
      dio: dio,
      base: 'https://h.example',
      iid: () => iid,
      enabled: true,
    );
    final fb = FirebaseBridge.I;
    await Store.I.setString(Store.kLoginSeen, '1');
    expect(await fb.deleteAccount(), isNull);
    expect(fb.debugDeleteCalls, ['server', 'reauth', 'server', 'disconnect']);
    expect(server.calls.where((c) => c == 'POST /account/delete').length, 2);
    expect(fb.signedIn, isFalse);
    expect(resets, 1);
  });

  test(
    'last sign-in older than 5 minutes re-auths before the first request',
    () async {
      final fb = FirebaseBridge.I;
      fb.debugLastSignInAt = DateTime.now().subtract(
        const Duration(minutes: 6),
      );
      await Store.I.setString(Store.kLoginSeen, '1');
      expect(await fb.deleteAccount(), isNull);
      expect(fb.debugDeleteCalls, ['reauth', 'server', 'disconnect']);
      expect(fb.signedIn, isFalse);
    },
  );

  test(
    '404 and plain 503 show अभी उपलब्ध नहीं है and keep local data',
    () async {
      for (final st in [404, 503]) {
        server = _Seq([
          (st, {'error': 'not_found'}),
        ]);
        final dio = Dio(
          BaseOptions(
            responseType: ResponseType.plain,
            validateStatus: (s) => s != null && s < 600,
          ),
        )..httpClientAdapter = server;
        SupportService.I = SupportService(
          dio: dio,
          base: 'https://h.example',
          iid: () => iid,
          enabled: true,
        );
        final fb = FirebaseBridge.I;
        fb.debugDeleteCalls.clear();
        await fb.debugSetAccount(
          const AccountInfo(email: 'a@gmail.com', name: 'A'),
        );
        await seedLocal();
        final err = await fb.deleteAccount();
        expect(err, contains('अभी उपलब्ध नहीं है'), reason: '$st');
        expect(fb.signedIn, isTrue, reason: '$st');
        expect(Store.I.getString(Store.kLoginSeen), '1', reason: '$st');
        expect(Store.I.getString('user-cache-name'), 'A', reason: '$st');
        expect(NaamCounter.I.count, 9, reason: '$st');
        expect(
          File('${Store.I.imagesDir}/page.jpg').existsSync(),
          isTrue,
          reason: '$st',
        );
        expect(resets, 0, reason: '$st');
        expect(fb.debugDeleteCalls, ['server'], reason: '$st');
      }
    },
  );

  test(
    '502 storage_unavailable with data_deleted shows retry and keeps the user signed in',
    () async {
      server = _Seq([
        (502, {'error': 'storage_unavailable', 'data_deleted': true}),
      ]);
      final dio = Dio(
        BaseOptions(
          responseType: ResponseType.plain,
          validateStatus: (s) => s != null && s < 600,
        ),
      )..httpClientAdapter = server;
      SupportService.I = SupportService(
        dio: dio,
        base: 'https://h.example',
        iid: () => iid,
        enabled: true,
      );
      final fb = FirebaseBridge.I;
      await seedLocal();
      final err = await fb.deleteAccount();
      expect(err, contains('कृपया फिर से कोशिश करें'));
      expect(fb.signedIn, isTrue);
      expect(Store.I.getString('user-cache-name'), 'A');
      expect(NaamCounter.I.count, 9);
      expect(resets, 0);
    },
  );

  testWidgets(
    'Settings has a Delete account entry that opens the destructive confirm',
    (t) async {
      LoginGate.enabled = false;
      UiPrefs.I.taskbar = false;
      await t.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const GranthApp(splash: false, links: false));
      await settle(t);
      AppNav.I.openLink('#/settings?s=account');
      await settle(t);
      final del = find.byKey(const ValueKey('set-account-delete'));
      expect(del, findsOneWidget);
      await t.tap(del);
      await settle(t);
      expect(
        find.byKey(const ValueKey('account-delete-dialog')),
        findsOneWidget,
      );
      expect(
        find.textContaining('हमेशा के लिए मिटा दिया जाएगा'),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('account-delete-cancel')));
      await settle(t);
      expect(FirebaseBridge.I.signedIn, isTrue);
    },
  );
}
