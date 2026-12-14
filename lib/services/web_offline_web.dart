import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'web_offline_logic.dart';

/// Browser side of the web offline library: Cache Storage (`granth-media-v1`) for page
/// pictures, `navigator.storage` for the quota, and a message to `sw.js` to keep the app shell.
/// Never localStorage (≈5 MB). Every call is guarded: a browser without these APIs just
/// reports "not supported" and the app works online as before.
class WebOffline {
  WebOffline._();

  static bool get supported {
    try {
      final w = web.window as JSObject;
      return w.has('caches') && (web.window.navigator as JSObject).has('serviceWorker');
    } catch (_) {
      return false;
    }
  }

  /// A service worker controls this tab (the app can start with no internet).
  static bool get swActive {
    try {
      return web.window.navigator.serviceWorker.controller != null;
    } catch (_) {
      return false;
    }
  }

  static Future<web.Cache> _open() => web.window.caches.open(kWebMediaCache).toDart;

  /// Downloads [url] into the offline cache (skipped when already there). [check] gets the
  /// bytes first: a cut-off / damaged picture is never saved.
  static Future<bool> savePage(String url, {bool Function(Uint8List bytes)? check}) async {
    try {
      final cache = await _open();
      final hit = await cache.match(url.toJS).toDart;
      if (hit != null) return true;
      final res = await web.window.fetch(url.toJS, web.RequestInit(mode: 'cors', cache: 'no-cache')).toDart;
      if (!res.ok) return false;
      final type = res.headers.get('content-type') ?? '';
      final bytes = (await res.arrayBuffer().toDart).toDart.asUint8List();
      if (bytes.length <= 32) return false;
      if (type.isNotEmpty && !type.startsWith('image/') && !type.startsWith('application/octet-stream')) return false;
      if (check != null && !check(bytes)) return false;
      final headers = web.Headers()
        ..set('content-type', type.isEmpty ? 'image/jpeg' : type)
        ..set('content-length', '${bytes.length}');
      final lm = res.headers.get('last-modified');
      if (lm != null) headers.set('last-modified', lm);
      await cache.put(url.toJS, web.Response(bytes.toJS, web.ResponseInit(status: 200, headers: headers))).toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Request URLs of every saved picture (one `keys()` call).
  static Future<Set<String>> savedUrls() async {
    try {
      final cache = await _open();
      final keys = (await cache.keys().toDart).toDart;
      return {for (final r in keys) r.url};
    } catch (_) {
      return const {};
    }
  }

  /// A saved picture's bytes (readers use this when there is no internet).
  static Future<Uint8List?> read(String url) async {
    try {
      final cache = await _open();
      final hit = await cache.match(url.toJS).toDart;
      if (hit == null) return null;
      final b = (await hit.arrayBuffer().toDart).toDart.asUint8List();
      return b.length > 32 ? b : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> drop(String url) async {
    try {
      final cache = await _open();
      await cache.delete(url.toJS).toDart;
    } catch (_) {}
  }

  /// "ऑफ़लाइन बंद करें": every saved picture leaves the browser.
  static Future<void> clear() async {
    try {
      await web.window.caches.delete(kWebMediaCache).toDart;
    } catch (_) {}
  }

  static Future<({int? usage, int? quota})> estimate() async {
    try {
      final e = await web.window.navigator.storage.estimate().toDart;
      final o = e as JSObject;
      final usage = o.has('usage') ? e.usage : null;
      final quota = o.has('quota') ? e.quota : null;
      return (usage: usage, quota: quota);
    } catch (_) {
      return (usage: null, quota: null);
    }
  }

  /// Asks the browser not to evict the offline library when the disk gets full.
  static Future<bool> persist() async {
    try {
      final s = web.window.navigator.storage;
      if ((await s.persisted().toDart).toDart) return true;
      return (await s.persist().toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  /// Tells `sw.js` to keep every app file this tab has loaded (and the core list), so the next
  /// start works with no internet even when the worker arrived after this page loaded.
  static Future<void> warmShell() async {
    try {
      final sw = web.window.navigator.serviceWorker;
      final reg = await sw.ready.toDart.timeout(const Duration(seconds: 8));
      final target = sw.controller ?? reg.active;
      if (target == null) return;
      final loaded = <String>[];
      final entries = web.window.performance.getEntriesByType('resource').toDart;
      for (final e in entries) {
        loaded.add(e.name);
      }
      final origin = web.window.location.origin;
      final urls = webShellUrls(loaded, origin);
      final msg = {'type': 'warm', 'urls': urls}.jsify();
      target.postMessage(msg);
    } catch (_) {}
  }
}
