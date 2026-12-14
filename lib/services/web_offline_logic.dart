/// Pure Dart rules of the web "App offline करें" download (no browser APIs, so they are
/// unit-tested on the VM). The browser part lives in `web_offline_web.dart`.
library;

/// Cache Storage bucket that holds the offline page pictures on web. Not versioned with the
/// build: an app update keeps the downloaded library. `web/sw.js` serves it cache-first.
const kWebMediaCache = 'granth-media-v1';

/// The web download stops when the browser's storage quota has less than this left
/// (Android stops at 150 MB free on the phone; a browser quota is a share of the disk).
const kWebLowSpaceBytes = 40 << 20;

/// Bytes the site may still store (quota − usage). Null when the browser does not say.
int? webFreeBytes(int? usage, int? quota) {
  if (usage == null || quota == null || quota <= 0) return null;
  final free = quota - usage;
  return free < 0 ? 0 : free;
}

/// True when the browser storage is too full to keep downloading pages.
bool webLowSpace(int? usage, int? quota) {
  final free = webFreeBytes(usage, quota);
  return free != null && free < kWebLowSpaceBytes;
}

/// Pages whose picture URL is in the browser cache. [cachedUrls] are the cache's request URLs.
Set<String> webSavedPaths(Iterable<String> paths, Iterable<String> cachedUrls, String Function(String path) urlFor) {
  final have = cachedUrls.toSet();
  return {for (final p in paths) if (have.contains(urlFor(p))) p};
}

String _size(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

/// The status line of the web offline card — the same wording and states as Android's card,
/// with the browser storage instead of the phone storage.
String webOfflineStatus({
  required bool on,
  required bool running,
  required bool checking,
  required int done,
  required int total,
  required bool lowSpace,
  required bool supported,
  int? usage,
  int? quota,
}) {
  if (!on) return 'ऑनलाइन देखने के लिए कुछ डाउनलोड नहीं होता। ऑफ़लाइन पढ़ने के लिए एक बार यहाँ टैप करें — सारे पेज इस ब्राउज़र में सेव होंगे और बिना इंटरनेट भी ऐप खुलेगा।';
  if (!supported) return 'यह ब्राउज़र पेज सेव नहीं कर सकता (Service Worker / Cache नहीं)। सूचियाँ ऑफ़लाइन रहेंगी; पेज पढ़ने के लिए Chrome या Play Store वाला ऐप इस्तेमाल करें।';
  final size = usage == null ? '' : ' · ${_size(usage)}';
  final room = webFreeBytes(usage, quota);
  final left = room == null ? '' : ' · ${_size(room)} जगह बाकी';
  if (running) return checking ? 'सेव हुए पेज जाँचे जा रहे हैं…' : 'डाउनलोड हो रहा है… $done${total > 0 ? ' / $total' : ''} पेज';
  if (lowSpace) return 'ब्राउज़र में जगह कम है। कुछ पेज सेव नहीं हुए।$left';
  if (total > 0 && done >= total) return 'ऑफ़लाइन तैयार$size';
  if (total > 0) return 'आंशिक ऑफ़लाइन · $done / $total पेज$size';
  return 'ऑफ़लाइन चालू$size';
}

/// Same-origin app files (and the Flutter engine from gstatic) worth keeping for an offline
/// start: what the page has already loaded, filtered from `performance` resource entries.
List<String> webShellUrls(Iterable<String> loaded, String origin) {
  final out = <String>{};
  for (final u in loaded) {
    final uri = Uri.tryParse(u);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) continue;
    final same = uri.origin == origin;
    final engine = uri.host == 'www.gstatic.com' && uri.path.startsWith('/flutter-canvaskit/');
    final fonts = uri.host == 'fonts.gstatic.com';
    if (!same && !engine && !fonts) continue;
    if (same && (uri.path.startsWith('/api/') || uri.path.endsWith('/sw.js') || uri.path == '/sw.js')) continue;
    out.add(uri.removeFragment().toString());
  }
  return out.toList();
}

/// App files the service worker keeps for an offline start, relative to the site root.
/// The bundled मंगलाचरण is here so Bhakti Bodh plays it with no internet.
const kWebCoreFiles = [
  './',
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'manifest.json',
  'favicon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'assets/FontManifest.json',
  'assets/AssetManifest.bin.json',
  'assets/AssetManifest.bin',
  'assets/fonts/MaterialIcons-Regular.otf',
  'assets/assets/brand/aarti/manglacharan.m4a',
];
