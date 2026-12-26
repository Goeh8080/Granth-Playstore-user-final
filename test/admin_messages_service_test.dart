import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/admin_messages_service.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('AdminMessagesService fetches unread messages and acks them', () async {
    final seenRequests = <RequestOptions>[];
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((opts) {
        seenRequests.add(opts);
        if (opts.path.endsWith('/user/messages')) {
          return ResponseBody.fromString(
            '{"items":[{"id":12,"target":"user","title":"","message":"Hello Goutam","created_at":"2026-12-26T00:00:00Z","created_ts":1798281000,"seen":false},{"id":13,"target":"all","title":"Notice","message":"Seen msg","created_at":"2026-12-26T00:00:00Z","created_ts":1798281001,"seen":true}],"unread":1}',
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return ResponseBody.fromString(
          '{"ok":true,"acked":1}',
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });

    final svc = AdminMessagesService(
      dio: dio,
      base: 'https://granth-admin.vedpuran8090.workers.dev',
      tokenLoader: () async => 'fake-firebase-token',
      enabled: true,
    );

    final items = await svc.fetchUnread();
    expect(items.length, 1);
    expect(items.first.id, 12);
    expect(items.first.displayTitle, 'संदेश');
    expect(items.first.message, 'Hello Goutam');
    expect(seenRequests.first.headers['Authorization'], 'Bearer fake-firebase-token');

    final acked = await svc.ack([12]);
    expect(acked, isTrue);
    expect(seenRequests.last.path, endsWith('/user/messages/ack'));
    expect((seenRequests.last.data as Map)['ids'], [12]);
    expect((seenRequests.last.data as Map)['id_token'], 'fake-firebase-token');

    // Already acked in this session -> filtered out even if server returns it again.
    final again = await svc.fetchUnread();
    expect(again, isEmpty);
  });

  test('AdminMessagesService fails silently on 401/503', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((opts) => ResponseBody.fromString('{"error":"auth_required"}', 401));
    final svc = AdminMessagesService(
      dio: dio,
      base: 'https://granth-admin.vedpuran8090.workers.dev',
      tokenLoader: () async => 'bad-token',
      enabled: true,
    );
    expect(await svc.fetchUnread(), isEmpty);
    expect(await svc.ack([1]), isFalse);
  });
}
