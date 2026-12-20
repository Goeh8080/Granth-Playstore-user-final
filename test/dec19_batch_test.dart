import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/config.dart';
import 'package:granthprabandhan/services/api.dart';
import 'package:granthprabandhan/services/feedback_replies.dart';
import 'package:granthprabandhan/services/user_profile_service.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/light_markdown.dart';

import 'helpers.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResp(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  setUpAll(() async {
    await setUpApp();
  });

  test('version bumped to 1.0.3+3', () {
    expect(kAppVersion, '1.0.3');
    expect(kBuildNumber, 3);
    expect(kAppFull, '1.0.3+3');
  });

  group('404-proof linking (root query links + legacy /open + fallback)', () {
    test('shareLink generates root query links', () {
      expect(shareLink('praman', '42'), 'https://granth.wnmsolutions.com/?id=42');
      expect(shareLink('topic', '7'), 'https://granth.wnmsolutions.com/?topic=7');
      expect(shareLink('granth', '9'), 'https://granth.wnmsolutions.com/?granth=9');
      expect(webShareBase(Uri.parse('https://granth-management.web.app/abc')), 'https://granth-management.web.app/');
    });

    test('hashFromLink accepts root query links, fragment links, and legacy /open links', () {
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/?id=42')), '#/pramans?id=42');
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/?topic=7')), '#/pramans?topic=7');
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/?granth=9')), '#/pramans?granth=9');
      expect(hashFromLink(Uri.parse('https://granth-management.web.app/?id=12')), '#/pramans?id=12');
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/open?id=42')), '#/pramans?id=42');
      expect(hashFromLink(Uri.parse('granth://open?id=42')), '#/pramans?id=42');
      // Plain root with no query/fragment should not hijack navigation
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/')), isNull);
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/other?id=5')), isNull);
    });

    test('web/index.html has modern #granth-loader + sw.js and web/open/index.html fallback exists', () {
      final idx = File('web/index.html').readAsStringSync();
      expect(idx.contains('id="granth-loader"'), isTrue);
      expect(idx.contains('flutter-first-frame'), isTrue);
      expect(idx.contains('icons/Icon-192.png'), isTrue);
      expect(idx.contains('google-site-verification'), isTrue);
      expect(idx.contains('sw.js'), isTrue);
      final sw = File('web/sw.js').readAsStringSync();
      expect(sw.contains('staleWhileRevalidate'), isTrue);
      expect(sw.contains('granth-shell-v2-'), isTrue);
      expect(sw.contains('isDynamicApi'), isTrue);
      final openFallback = File('web/open/index.html').readAsStringSync();
      expect(openFallback.contains('window.location.replace'), isTrue);
    });
  });

  group('AI Key Notes Pramaan Markdown hyperlinks (t722u)', () {
    test('inlineSpan parses clickable [label](url) and markdownPlain keeps clean label', () {
      String? tapped;
      final span = inlineSpan(
        'देखें [गीता प्रमाण 42](https://granth.wnmsolutions.com/?id=42) और **मुख्य बात**।',
        const TextStyle(),
        onLinkTap: (u) => tapped = u,
      );
      expect(markdownPlain('देखें [गीता प्रमाण 42](https://granth.wnmsolutions.com/?id=42) और **मुख्य बात**।'), 'देखें गीता प्रमाण 42 और मुख्य बात।');
      final linkSpan = span.children!.whereType<TextSpan>().firstWhere((s) => s.text == 'गीता प्रमाण 42');
      expect(linkSpan.recognizer, isA<TapGestureRecognizer>());
      (linkSpan.recognizer! as TapGestureRecognizer).onTap!();
      expect(tapped, 'https://granth.wnmsolutions.com/?id=42');
    });

    test('openAppOrExternalUrl routes granth links in-app via AppNav', () {
      AppNav.I.openLink('#/dashboard');
      openAppOrExternalUrl('https://granth.wnmsolutions.com/?id=99');
      expect(AppNav.I.route.pramanId, '99');
      openAppOrExternalUrl('https://granth-management.web.app/open?granth=5');
      expect(AppNav.I.route.granthId, '5');
      openAppOrExternalUrl('granth://open?topic=3');
      expect(AppNav.I.route.topicId, '3');
    });
  });

  group('UserProfileService locked contract (GET/POST /user/profile)', () {
    test('validateUserProfile enforces backend bounds', () {
      expect(
        validateUserProfile(
          name: 'Goutam',
          surname: 'Choubey',
          mobile: '9876543210',
          ageText: '28',
          country: 'India',
          state: 'MP',
          district: 'Bhopal',
          city: 'Bhopal',
        ),
        isNull,
      );
      expect(
        validateUserProfile(
          name: 'Goutam',
          surname: 'Choubey',
          mobile: '123',
          ageText: '28',
          country: 'India',
          state: 'MP',
          district: 'Bhopal',
          city: 'Bhopal',
        ),
        isNotNull,
      );
      expect(
        validateUserProfile(
          name: 'Goutam',
          surname: 'Choubey',
          mobile: '9876543210',
          ageText: '3',
          country: 'India',
          state: 'MP',
          district: 'Bhopal',
          city: 'Bhopal',
        ),
        isNotNull,
      );
    });

    test('POST /user/profile sends Bearer + fields + id_token and marks completed', () async {
      RequestOptions? captured;
      final dio = Dio(BaseOptions(responseType: ResponseType.plain, validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = _FakeAdapter((opts) async {
          captured = opts;
          return _jsonResp(200, {
            'ok': true,
            'exists': true,
            'completed': true,
            'uid': 'u1',
            'profile': {
              'name': 'Goutam',
              'surname': 'Choubey',
              'mobile': '9876543210',
              'age': 28,
              'country': 'India',
              'state': 'MP',
              'district': 'Bhopal',
              'city': 'Bhopal',
            },
          });
        });

      final svc = UserProfileService(
        dio: dio,
        base: 'https://example.workers.dev',
        enabled: true,
        tokenLoader: () async => 'tok-123',
      );

      final err = await svc.save(const UserProfile(
        name: 'Goutam',
        surname: 'Choubey',
        mobile: '9876543210',
        age: 28,
        country: 'India',
        state: 'MP',
        district: 'Bhopal',
        city: 'Bhopal',
      ));

      expect(err, isNull);
      expect(svc.completed, isTrue);
      expect(svc.needsOnboarding, isFalse);
      expect(captured?.path, 'https://example.workers.dev/user/profile');
      expect(captured?.headers['Authorization'], 'Bearer tok-123');
      final body = jsonDecode(captured!.data as String) as Map<String, dynamic>;
      expect(body['surname'], 'Choubey');
      expect(body['age'], 28);
      expect(body['id_token'], 'tok-123');
    });
  });

  group('FeedbackReplyService locked contract (GET /feedback/my + POST /feedback/my/ack)', () {
    test('poll notifies on unread admin_reply and loadHistory auto-acks', () async {
      final calls = <String>[];
      var notifiedCount = 0;
      String? notifiedText;

      final dio = Dio(BaseOptions(responseType: ResponseType.plain, validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = _FakeAdapter((opts) async {
          calls.add('${opts.method} ${opts.path}');
          if (opts.path.endsWith('/feedback/my')) {
            return _jsonResp(200, {
              'items': [
                {
                  'id': 42,
                  'message': 'Nice app',
                  'rating': 5,
                  'created_at': '2026-12-19T10:00:00Z',
                  'admin_reply': 'Sat Saheb, thank you!',
                  'replied_at': '2026-12-19T11:00:00Z',
                  'replied_ts': 1797678000,
                  'seen': false,
                },
              ],
              'next_since': 1797678000,
              'has_more': false,
              'unread_replies': 1,
            });
          }
          if (opts.path.endsWith('/feedback/my/ack')) {
            return _jsonResp(200, {'ok': true, 'acked': 1});
          }
          return _jsonResp(404, {'error': 'not_found'});
        });

      final svc = FeedbackReplyService(
        dio: dio,
        base: 'https://example.workers.dev',
        enabled: true,
        tokenLoader: () async => 'tok-fb',
        notify: (c, t) async {
          notifiedCount = c;
          notifiedText = t;
        },
      );

      final count = await svc.poll(force: true);
      expect(count, 1);
      expect(notifiedCount, 1);
      expect(notifiedText, 'Sat Saheb, thank you!');
      expect(svc.unreadReplies, 1);

      await svc.loadHistory(autoAck: true);
      expect(svc.history.length, 1);
      expect(svc.history.first.seen, isTrue);
      expect(svc.unreadReplies, 0);
      expect(calls, contains('POST https://example.workers.dev/feedback/my/ack'));
    });
  });
}
