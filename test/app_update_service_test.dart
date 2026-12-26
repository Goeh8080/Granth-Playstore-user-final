import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/app_update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AppUpdateService respects reshow=false dismissal across sessions', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((opts) => ResponseBody.fromString(
            '{"enabled":true,"active":true,"id":"upd_100","title":"Naya Update","latestVersion":"1.0.4+4","message":"Update now","linkType":"apk","apkUrl":"https://example.com/a.apk","playUrl":null,"downloadUrl":"https://example.com/a.apk","reshow":false,"updatedAt":"2026-12-26T00:00:00Z"}',
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          ));

    final svc1 = AppUpdateService(dio: dio, base: 'https://granth-admin.vedpuran8090.workers.dev', enabled: true);
    final cfg = await svc1.checkForUpdate();
    expect(cfg, isNotNull);
    expect(cfg!.displayTitle, 'Naya Update');
    expect(cfg.latestVersion, '1.0.4+4');
    expect(cfg.downloadUrl, 'https://example.com/a.apk');

    await svc1.markDismissed(cfg);
    expect(await svc1.checkForUpdate(), isNull);

    // Fresh service instance (new app launch) should also stay dismissed when reshow=false.
    final svc2 = AppUpdateService(dio: dio, base: 'https://granth-admin.vedpuran8090.workers.dev', enabled: true);
    expect(await svc2.checkForUpdate(), isNull);
  });

  test('AppUpdateService respects reshow=true across sessions but not in same session', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((opts) => ResponseBody.fromString(
            '{"enabled":true,"active":true,"id":"upd_200","title":"Update","latestVersion":"1.0.5+5","message":"Msg","linkType":"play_store","apkUrl":null,"playUrl":"https://play.google.com/store/apps/details?id=com.granth.app","downloadUrl":"https://play.google.com/store/apps/details?id=com.granth.app","reshow":true,"updatedAt":"2026-12-26T00:00:00Z"}',
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          ));

    final svc1 = AppUpdateService(dio: dio, base: 'https://granth-admin.vedpuran8090.workers.dev', enabled: true);
    final cfg1 = await svc1.checkForUpdate();
    expect(cfg1, isNotNull);
    await svc1.markDismissed(cfg1!);
    expect(await svc1.checkForUpdate(), isNull);

    // New session with reshow=true shows again.
    final svc2 = AppUpdateService(dio: dio, base: 'https://granth-admin.vedpuran8090.workers.dev', enabled: true);
    expect(await svc2.checkForUpdate(), isNotNull);
  });

  test('AppUpdateService returns null when disabled or error', () async {
    final dioOff = Dio()
      ..httpClientAdapter = _FakeAdapter((opts) => ResponseBody.fromString(
            '{"enabled":false,"active":false,"id":null,"downloadUrl":null,"reshow":false}',
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          ));
    final svcOff = AppUpdateService(dio: dioOff, base: 'https://granth-admin.vedpuran8090.workers.dev', enabled: true);
    expect(await svcOff.checkForUpdate(), isNull);
  });
}
