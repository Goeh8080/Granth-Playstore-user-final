// Dec 14: web usage tracking (Admin CONTRACT §46 / §47). Everything runs against fakes.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/admin_sync.dart';
import 'package:granthprabandhan/services/analytics.dart';
import 'package:granthprabandhan/services/presence.dart';
import 'package:granthprabandhan/services/remote_config.dart';

import 'helpers.dart';

class Net implements HttpClientAdapter {
  final List<RequestOptions> opts = [];
  final List<String> bodies = [];
  final List<int> script = [];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? req, Future<void>? cancel) async {
    final raw = <int>[];
    await for (final c in req ?? const Stream<Uint8List>.empty()) {
      raw.addAll(c);
    }
    opts.add(o);
    bodies.add(utf8.decode(raw));
    return ResponseBody.fromString('{"id":7}', script.isEmpty ? 204 : script.removeAt(0));
  }

  @override
  void close({bool force = false}) {}
}

typedef KeepCall = ({String url, String body, Map<String, String> headers});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const iid = '0123456789abcdef0123456789abcdef';

  group('presence on the web', () {
    late Net net;
    late List<KeepCall> keep;
    late List<({String url, String body})> beacons;
    int? keepResult;

    Presence make({String key = 'gak_test', String? token = 'TOKEN1'}) => Presence(
      dio: Dio()..httpClientAdapter = net,
      base: 'https://w.example/',
      appKey: key,
      iid: () => iid,
      uid: () => null,
      screen: () => 'home',
      token: (_) async => token,
      enabled: true,
      web: true,
      keepalive: (u, b, h) async {
        keep.add((url: u, body: b, headers: h));
        return keepResult;
      },
      beacon: (u, b) {
        beacons.add((url: u, body: b));
        return true;
      },
    );

    setUp(() {
      net = Net();
      keep = [];
      beacons = [];
      keepResult = 204;
    });

    testWidgets('heartbeat: platform web, X-App-Key header, 32-hex install_id, id_token when signed in', (t) async {
      final p = make()..start();
      await t.pump(const Duration(milliseconds: 10));
      expect(net.opts.single.uri.path, '/presence/heartbeat');
      expect(net.opts.single.headers['X-App-Key'], 'gak_test');
      final b = jsonDecode(net.bodies.single) as Map;
      expect(b['platform'], 'web');
      expect(b['install_id'], matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(b['screen'], 'home');
      expect(b['app_version'], '1.0.0');
      expect(b['id_token'], 'TOKEN1');
      expect(b.containsKey('app_key'), isFalse); // the key travels in the header, not the body
      p.stop();
    });

    testWidgets('tab hidden / pagehide: leave goes out at once as a keep-alive fetch (header key + last token); the 20 s timer stops', (t) async {
      final p = make()..start();
      await t.pump(const Duration(milliseconds: 10));
      p.debugLeave();
      expect(keep, hasLength(1));
      expect(keep.single.url, 'https://w.example/presence/leave');
      expect(keep.single.headers['X-App-Key'], 'gak_test');
      expect(keep.single.headers['Content-Type'], 'application/json');
      final b = jsonDecode(keep.single.body) as Map;
      expect(b['platform'], 'web');
      expect(b['install_id'], iid);
      expect(b['id_token'], 'TOKEN1');
      expect(beacons, isEmpty);
      final before = net.opts.length;
      await t.pump(const Duration(seconds: 45));
      expect(net.opts.length, before, reason: 'no heartbeat while the tab is hidden');
      p.debugLeave(); // already left: nothing more
      expect(keep, hasLength(1));
      p.stop();
    });

    testWidgets('no keep-alive fetch in this browser: sendBeacon with app_key (and token) in the BODY', (t) async {
      keepResult = null;
      final p = make()..start();
      await t.pump(const Duration(milliseconds: 10));
      p.debugLeave();
      await t.pump(const Duration(milliseconds: 10));
      expect(beacons, hasLength(1));
      expect(beacons.single.url, 'https://w.example/presence/leave');
      final b = jsonDecode(beacons.single.body) as Map;
      expect(b['app_key'], 'gak_test');
      expect(b['id_token'], 'TOKEN1');
      expect(b['platform'], 'web');
      p.stop();
    });

    testWidgets('signed out and no key: no id_token, no key anywhere', (t) async {
      final p = make(key: '', token: null)..start();
      await t.pump(const Duration(milliseconds: 10));
      p.debugLeave();
      expect(net.opts.single.headers.containsKey('X-App-Key'), isFalse);
      expect(keep.single.headers.containsKey('X-App-Key'), isFalse);
      final b = jsonDecode(keep.single.body) as Map;
      expect(b.containsKey('id_token'), isFalse);
      expect(b.containsKey('app_key'), isFalse);
      p.stop();
    });

    testWidgets('401 / 500 from the server is ignored (backend not deployed yet): nothing throws', (t) async {
      net.script.addAll([401, 500]);
      keepResult = 401;
      final p = make()..start();
      await t.pump(const Duration(milliseconds: 10));
      await t.pump(const Duration(seconds: 20));
      p.debugLeave();
      await t.pump(const Duration(milliseconds: 10));
      expect(t.takeException(), isNull);
      p.stop();
    });
  });

  group('events on the web', () {
    late Net net;
    late List<KeepCall> keep;
    late RemoteConfig cfg;
    late DateTime clock;
    int? keepResult;

    Analytics make() => Analytics(
      dio: Dio()..httpClientAdapter = net,
      now: () => clock,
      config: () => cfg,
      url: 'https://ev.test/events',
      enabled: true,
      appKey: 'gak_test',
      web: true,
      keepalive: (u, b, h) async {
        keep.add((url: u, body: b, headers: h));
        return keepResult;
      },
    );

    setUp(() async {
      await setUpApp();
      net = Net();
      keep = [];
      keepResult = 204;
      cfg = RemoteConfig(publicKey: const [])..enabled = false;
      clock = DateTime.utc(2026, 12, 14, 9);
    });

    test('batch carries os + platform web, is NOT gzipped and has the X-App-Key header', () async {
      final an = make()..start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      clock = clock.add(const Duration(seconds: 40));
      an.named('app_open');
      await an.flush(force: true);
      final o = net.opts.single;
      expect(o.headers.containsKey('Content-Encoding'), isFalse);
      expect(o.headers['X-App-Key'], 'gak_test');
      final b = jsonDecode(net.bodies.single) as Map;
      expect(b['os'], 'web');
      expect(b['platform'], 'web');
      expect(b['app'], matches(RegExp(r'^[0-9A-Za-z.+_-]{1,24}$')));
      expect(b['iid'], matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(keep, isEmpty);
    });

    test('tab hidden after 30 s or more: the batch goes out as a keep-alive fetch (no dio), once', () async {
      final an = make()..start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      clock = clock.add(const Duration(seconds: 45));
      an.webHidden(pageHide: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(net.opts, isEmpty);
      expect(keep, hasLength(1));
      expect(keep.single.url, 'https://ev.test/events');
      expect(keep.single.headers['X-App-Key'], 'gak_test');
      final b = jsonDecode(keep.single.body) as Map;
      expect(b['os'], 'web');
      expect(b['platform'], 'web');
      expect(b['fg_s'], 45);
      an.webHidden(pageHide: true); // pagehide right after: nothing new to send
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(keep, hasLength(1));
    });

    test('a short tab switch (under 30 s) sends nothing; closing the page (pagehide) does', () async {
      final an = make()..start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      clock = clock.add(const Duration(seconds: 10));
      an.webHidden(pageHide: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(keep, isEmpty);
      an.webHidden(pageHide: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(keep, hasLength(1));
      expect((jsonDecode(keep.single.body) as Map)['fg_s'], 10);
    });

    test('keep-alive unsupported: the batch stays queued and a later normal flush sends it', () async {
      keepResult = null;
      final an = make()..start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      clock = clock.add(const Duration(seconds: 60));
      an.webHidden(pageHide: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(keep, hasLength(1));
      expect(an.debugQueue, hasLength(1));
      await an.flush();
      expect(net.opts, hasLength(1));
      expect((jsonDecode(net.bodies.single) as Map)['batch_id'], (jsonDecode(keep.single.body) as Map)['batch_id']);
      expect(an.debugQueue, isEmpty);
    });
  });

  group('AI-3 (§47)', () {
    late Net net;
    AdminSync sync(Future<String?> Function() token) => AdminSync(
      dio: Dio()..httpClientAdapter = net,
      base: 'https://adm.test',
      appKey: 'gak_test',
      iid: () => iid,
      enabled: true,
      token: token,
      notify: (_, _) async {},
    );

    setUp(() async {
      await setUpApp();
      net = Net();
    });

    test('ask: Bearer ID token + X-App-Key; a 401 invalid_token is retried once with a fresh token', () async {
      net.script.addAll([401, 202]);
      var n = 0;
      final s = sync(() async => ['tok', ++n].join());
      final r = await s.sendQuestion('यह प्रश्न admin के लिए है');
      expect(r.ok, isTrue);
      expect(net.opts, hasLength(2));
      expect(net.opts[0].headers['Authorization'], 'Bearer tok1');
      expect(net.opts[1].headers['Authorization'], 'Bearer tok2');
      expect(net.opts[1].headers['X-App-Key'], 'gak_test');
      final b = jsonDecode(net.bodies[1]) as Map;
      expect(b['platform'], isIn(['web', 'android'])); // 'web' in the browser build (kIsWeb)
      expect(b['question'], 'यह प्रश्न admin के लिए है');
    });

    test('signed out: no Authorization header and no retry on a 401', () async {
      net.script.add(401);
      final r = await sync(() async => null).sendQuestion('प्रश्न जो admin तक जाए');
      expect(r.ok, isFalse);
      expect(net.opts, hasLength(1));
      expect(net.opts.single.headers.containsKey('Authorization'), isFalse);
    });

    test('poll: GET /ai/my-questions with since + include_seen=0 + Bearer (signed in, even before any question was asked)', () async {
      net.script.add(200);
      await sync(() async => 'tokX').poll(force: true);
      final o = net.opts.where((e) => e.uri.path == '/ai/my-questions').single;
      expect(o.method, 'GET');
      expect(o.headers['Authorization'], 'Bearer tokX');
      expect(o.uri.queryParameters['include_seen'], '0');
      expect(o.uri.queryParameters.containsKey('since'), isTrue);
    });
  });

  test('no browser request is made with credentials (withCredentials / credentials: include never set)', () {
    for (final f in ['lib/services/presence.dart', 'lib/services/analytics.dart', 'lib/services/admin_sync.dart', 'lib/services/web_lifecycle_web.dart', 'lib/util/http_adapter_web.dart']) {
      final t = File(f).readAsStringSync();
      expect(t.contains('withCredentials'), isFalse, reason: f);
      expect(t.contains("credentials: 'include'"), isFalse, reason: f);
    }
    expect(File('lib/services/web_lifecycle_web.dart').readAsStringSync(), contains("credentials: 'omit'"));
  });

  test('the web job gets the APP_KEY secret as a dart-define (so /presence/* is not a 401)', () {
    final w = File('.github/workflows/android-apk.yml').readAsStringSync();
    final web = w.substring(w.indexOf('\n  web:'));
    expect(web, contains('APP_KEY: ' r'$' '{{ secrets.APP_KEY }}'));
    expect(web, contains('--dart-define-from-file'));
  });
}
