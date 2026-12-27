import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Catalog / media origin. Android / Windows talk to the PHP site directly; the web build goes
/// through the granth-admin Worker's read-only CORS proxy (the PHP API sends no CORS headers).
const kNativeOrigin = 'https://granth-prabandhan.wnmsolutions.com';
const kWebOrigin = 'https://granth-admin.vedpuran8090.workers.dev/web-proxy';
String get kOrigin => kIsWeb ? kWebOrigin : kNativeOrigin;

/// VIP media origin (same Worker on every platform).
const kVipMediaOrigin = 'https://granth-admin.vedpuran8090.workers.dev';

/// Share links (Nov 2026: own domain). Old granth.grok.me links still open (router + manifest).
/// The web build shares its own address (e.g. https://granth.wnmsolutions.com/open?id=…).
///
/// Dec 13: one link for Android and web: `https://granth.wnmsolutions.com/open?…`. With the app
/// installed Android opens it in the app (verified App Link, web/.well-known/assetlinks.json);
/// otherwise it opens the web app at the same Topic / Granth / Pramaan.
const kShareDomain = 'granth.wnmsolutions.com';
/// Dec 19 (1.0.3+3): share root query links (`https://granth.wnmsolutions.com/?id=…`) so both
/// Android and Web open directly on the web app with zero 404 on any static/LiteSpeed host.
/// Legacy `/open?…` links still work via router.dart, web/open/index.html, and web/.htaccess.
const kWebShareBase = 'https://$kShareDomain/';
const kNativeShareBase = 'https://$kShareDomain/';
String get kShareBase => kIsWeb ? webShareBase(Uri.base) : kNativeShareBase;

/// The web build shares its own address (granth.wnmsolutions.com, granth-management.web.app …).
String webShareBase(Uri base) => (base.scheme == 'https' || base.scheme == 'http') && base.host.isNotEmpty ? '${base.origin}/' : kWebShareBase;

/// Hosts whose `/open` links the app opens (new first, old kept for links already shared).
const kShareHosts = {kShareDomain, 'granth-management.web.app', 'granthprabandhan.pages.dev', 'granth.grok.me'};

/// Store page of this app (Settings → ऐप शेयर करें).
/// Android application id (t305 rename; was com.wnm.granthprabandhan).
const kPackageId = 'com.granth.app.user';
const kPlayStoreUrl = 'https://play.google.com/store/apps/details?id=$kPackageId';
/// Closed-testing listing — the public Play Store page is not live yet (14-day closed test).
const kClosedTestingUrl = 'https://play.google.com/apps/testing/$kPackageId';
/// Bundled app-share target until the admin sets `ui.share_url`.
const kDefaultAppShareUrl = kClosedTestingUrl;

final RegExp _mediaPath = RegExp(r'^(granths|uploads)/[A-Za-z0-9_.-]+$');

/// Same rules as `Kt()` in the web bundle: only `granths/…` and `uploads/…` are images.
final RegExp _vipMediaPath = RegExp(r'^vip/media/.+$');

/// VIP media key (`vip/media/<key>`) from a Worker URL or path, else null.
String? vipMediaPath(String? input) {
  if (input == null) return null;
  var t = input.trim();
  if (t.isEmpty) return null;
  if (t.startsWith('http://') || t.startsWith('https://')) {
    final u = Uri.tryParse(t);
    if (u == null) return null;
    t = u.path;
  }
  t = t.replaceFirst(RegExp(r'^/+'), '');
  if (t.contains('..')) return null;
  return _vipMediaPath.hasMatch(t) ? t : null;
}

String? mediaPath(String? input) {
  if (input == null) return null;
  var t = input.trim();
  if (t.isEmpty) return null;
  if (t.startsWith('http://') || t.startsWith('https://')) {
    final u = Uri.tryParse(t);
    if (u == null) return null;
    t = u.path;
  }
  t = t.replaceFirst(RegExp(r'^/+'), '');
  if (_mediaPath.hasMatch(t)) return t;
  // VIP (Limited) Granth pictures: served by the admin Worker itself (`/vip/media/<key>`).
  if (!t.contains('..') && _vipMediaPath.hasMatch(t)) return t;
  return null;
}

/// Where a picture is fetched from. VIP media lives on the admin Worker with CORS `*`, so the
/// web build loads it directly (never through `/web-proxy`).
String mediaUrl(String path) => path.startsWith('vip/media/') ? '$kVipMediaOrigin/$path' : '$kOrigin/$path';

/// `ge()` — share link used by the original app.
String shareLink(String kind, String id) => id.isEmpty ? 'granth://open' : '$kShareBase?${kind == 'praman' ? 'id' : kind}=${Uri.encodeComponent(id)}';

/// YouTube video id (`Xt()` plus shorts / live / embed / `ID?si=` share links).
final _ytId = RegExp(r'^[\w-]{11}$');
final _ytIdToken = RegExp(r'^([\w-]{11})(?:[?&#/\s]|$)');
final _ytInUrl = RegExp(r'(?:embed/|shorts/|live/|/(?:v|e)/|v=|youtu\.be/)([\w-]{11})');

String? youtubeId(String? input) {
  var t = (input ?? '').replaceAll(RegExp(r'[\u200B\u00A0]'), ' ').trim();
  if (t.isEmpty) return null;
  if (_ytId.hasMatch(t)) return t;
  // The live catalog stores share-link leftovers on a bare id: `B410lqQ8UIM?si=…`.
  if (!t.contains('://') && !t.toLowerCase().contains('youtu')) {
    final m = _ytIdToken.firstMatch(t);
    if (m != null) return m.group(1);
  }
  var raw = t;
  if (!raw.contains('://') && (raw.contains('youtu') || raw.startsWith('www.'))) {
    raw = 'https://$raw';
  }
  final u = Uri.tryParse(raw);
  if (u != null && u.host.isNotEmpty) {
    final host = u.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    if (host == 'youtu.be' || host == 'm.youtu.be') {
      final id = u.pathSegments.isNotEmpty ? u.pathSegments.first : '';
      if (_ytId.hasMatch(id)) return id;
    }
    if (host.endsWith('youtube.com') || host.endsWith('youtube-nocookie.com')) {
      final v = u.queryParameters['v'];
      if (v != null && _ytId.hasMatch(v)) return v;
      if (u.pathSegments.length >= 2 && const {'embed', 'shorts', 'live', 'v', 'e'}.contains(u.pathSegments.first)) {
        final id = u.pathSegments[1];
        if (_ytId.hasMatch(id)) return id;
      }
    }
  }
  return _ytInUrl.firstMatch(t)?.group(1);
}

/// Seconds from `t` / `start` in a YouTube URL (`42`, `42s`, `1m30s`, `1:02:03`).
int youtubeTimeToSeconds(String? raw) {
  final s = (raw ?? '').trim();
  if (s.isEmpty) return 0;
  final n = int.tryParse(s);
  if (n != null) return n < 0 ? 0 : n;
  final clock = RegExp(r'^(\d+):([0-5]?\d)(?::([0-5]?\d))?$').firstMatch(s);
  if (clock != null) {
    if (clock.group(3) != null) {
      return int.parse(clock.group(1)!) * 3600 + int.parse(clock.group(2)!) * 60 + int.parse(clock.group(3)!);
    }
    return int.parse(clock.group(1)!) * 60 + int.parse(clock.group(2)!);
  }
  final m = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$', caseSensitive: false).firstMatch(s);
  if (m != null && m.group(0)!.isNotEmpty) {
    return (int.tryParse(m.group(1) ?? '') ?? 0) * 3600 + (int.tryParse(m.group(2) ?? '') ?? 0) * 60 + (int.tryParse(m.group(3) ?? '') ?? 0);
  }
  return 0;
}

/// Start second: the catalog `youtube_start` field wins when set, else `t` / `start` on the URL.
int youtubeStartSeconds(String? input, [int declared = 0]) {
  if (declared > 0) return declared;
  var t = (input ?? '').trim();
  if (t.isEmpty) return 0;
  if (!t.contains('://') && !t.contains('?') && !t.contains('#')) return 0;
  if (!t.contains('://')) t = t.contains('youtu') || t.startsWith('www.') ? 'https://$t' : 'https://youtube.com/watch?v=_&$t';
  final u = Uri.tryParse(t);
  if (u == null) return 0;
  final q = {...u.queryParameters};
  if (u.fragment.startsWith('t=')) q.putIfAbsent('t', () => u.fragment.substring(2));
  return youtubeTimeToSeconds(q['t'] ?? q['start']);
}

class Api {
  Api({Dio? dio, this.timeout = const Duration(seconds: 20)})
      : dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ));
  final Dio dio;

  /// Upper bound for one whole catalog fetch, so a stalled network can never hang a sync.
  final Duration timeout;

  Future<Object?> _body(String request) async {
    // The server answers JSON with `Content-Type: text/html`, so Dio would hand back a raw
    // String for ResponseType.json. Always read plain text and decode it ourselves.
    final r = await dio.get<dynamic>(
      '$kOrigin/api/index.php',
      queryParameters: {'request': request},
      options: Options(responseType: ResponseType.plain),
    );
    return r.data;
  }

  Future<Catalog> fetchCatalog() async {
    final res = await Future.wait([_body('getTopics'), _body('getGranths'), _body('getPramans')]).timeout(timeout);
    final args = <Object?>[...res, DateTime.now().millisecondsSinceEpoch];
    // ~1.5 MB of JSON: decoding it (and the compare key / file text) took a few hundred ms
    // of the UI thread on a phone, a visible stall on every 2-minute sync. Done off-thread.
    final size = res.fold<int>(0, (n, b) => n + (b is String ? b.length : 0));
    return size > 200000 ? compute(parseCatalog, args) : parseCatalog(args);
  }
}

/// The three API bodies → the catalog, with its compare key and file text worked out too.
Catalog parseCatalog(List<Object?> a) {
  final c = applyCatalogRules(Catalog(
    topics: decodeApiList(a[0], 'getTopics').map(Topic.new).toList(),
    granths: decodeApiList(a[1], 'getGranths').map(Granth.new).toList(),
    pramans: decodeApiList(a[2], 'getPramans').map(Praman.new).toList(),
    syncedAt: a[3] as int?,
  ));
  return Catalog(
    topics: c.topics,
    granths: c.granths,
    pramans: c.pramans,
    syncedAt: c.syncedAt,
    contentKey: catalogContentKey(c),
    fileText: jsonEncode(c.toJson()),
  );
}

/// `catalog.json` → the catalog and its compare key (off the UI thread for big files).
Catalog? loadCatalogText(String text) {
  // Any saved file is read: with or without a BOM, and extra / missing fields (a file from
  // another app version) are fine.
  final t = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final c = Catalog.fromJson(jsonDecode(t));
  if (c == null) return null;
  return Catalog(topics: c.topics, granths: c.granths, pramans: c.pramans, syncedAt: c.syncedAt, contentKey: catalogContentKey(c));
}

/// Accepts the API body as a decoded Map or as raw JSON text (any content type, optional BOM)
/// and returns the `data` list, or throws a [FormatException]/[StateError].
@visibleForTesting
List<Map<String, dynamic>> decodeApiList(Object? data, String request) {
  Object? body = data;
  if (body is List<int>) body = utf8.decode(body, allowMalformed: true);
  if (body is String) {
    var t = body.trim();
    if (t.startsWith('\uFEFF')) t = t.substring(1);
    body = jsonDecode(t);
  }
  if (body is! Map || body['success'] != true || body['data'] is! List) throw StateError('$request empty');
  return (body['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// `qe()` with no local drafts: drop pramans whose granth is missing and recompute counts.
Catalog applyCatalogRules(Catalog c) {
  final granthIds = c.granths.map((g) => g.id).toSet();
  final pramans = c.pramans.where((p) => p.granthId.isEmpty || granthIds.contains(p.granthId)).toList();
  final byGranth = <String, int>{};
  final byTopic = <String, int>{};
  for (final p in pramans) {
    byGranth[p.granthId] = (byGranth[p.granthId] ?? 0) + 1;
    byTopic[p.topicId] = (byTopic[p.topicId] ?? 0) + 1;
  }
  final granthByTopic = <String, int>{};
  for (final g in c.granths) {
    final t = '${g.raw['topic_id'] ?? ''}';
    if (t.isNotEmpty && t != 'null') granthByTopic[t] = (granthByTopic[t] ?? 0) + 1;
  }
  return Catalog(
    topics: c.topics
        .map((t) => Topic({...t.raw, 'granth_count': '${granthByTopic[t.id] ?? 0}', 'praman_count': '${byTopic[t.id] ?? 0}'}))
        .toList(),
    granths: c.granths.map((g) => Granth({...g.raw, 'pramanCount': '${byGranth[g.id] ?? 0}'})).toList(),
    pramans: pramans,
    syncedAt: c.syncedAt,
  );
}
