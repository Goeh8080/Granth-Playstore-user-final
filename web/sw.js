/* Granth-Prabandhan web app — cache-first offline service worker (Dec 20, 2026).
 *
 * - App shell (./, index.html, flutter_bootstrap.js, main.dart.js, version.json, manifest.json)
 *   and static pages (/about/, /privacy/, /terms/, /open/):
 *   Cache-First with background Stale-While-Revalidate — repeat opens paint from device cache
 *   in ~10–20 ms with zero network wait while silently refreshing for the next visit.
 * - Assets, fonts, icons, CanvasKit (local or www.gstatic.com), fonts.gstatic.com: cache first.
 * - Page pictures saved by Settings → "App offline करें" (Cache "granth-media-v1", written by the
 *   app): served from that cache first, otherwise from the network (never cached here).
 * - Range requests (audio / video, e.g. the bundled मंगलाचरण) are answered from the cache
 *   with 206 slices, so Safari and Chrome both play them offline.
 * - Static pages /about/, /privacy/, /terms/, /open/ and verification files are never replaced
 *   by the app's index.html.
 * - API (granth-admin.vedpuran8090.workers.dev, granth-ai, /api/), Firebase Auth (/__/),
 *   Google APIs and analytics: never cached, always untouched.
 *
 * BUILD is stamped by CI (.github/workflows/android-apk.yml, web job) with the commit, so every
 * release is a new worker: its caches start fresh and the old ones are removed on activate.
 */
'use strict';

const BUILD = '__GRANTH_BUILD__';
const SHELL = 'granth-shell-v2-' + BUILD;
const RUNTIME = 'granth-runtime-v2-' + BUILD;
const MEDIA = 'granth-media-v1'; // must match kWebMediaCache in lib/services/web_offline_logic.dart
const NETWORK_TIMEOUT_MS = 6000;

// Keep in sync with kWebCoreFiles (lib/services/web_offline_logic.dart).
const CORE = [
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

// Public static web pages warmed into device cache for instant repeat opens.
const STATIC_PRECACHE = [
  'about/',
  'privacy/',
  'terms/',
  'open/',
];

const SCOPE = new URL(self.registration ? self.registration.scope : self.location.href);
const SHELL_FILES = ['index.html', 'flutter_bootstrap.js', 'main.dart.js', 'version.json', 'manifest.json'];
const STATIC_PAGES = /^(about|privacy|terms|open)(\/|$)|^\.well-known\/|^google[0-9a-z_-]*\.html$|^sw\.js$/i;
const MEDIA_PATH = /\/web-proxy\/(granths|uploads)\/[A-Za-z0-9_.-]+$/;

function rel(url) {
  // Path inside the app's scope, without the leading slash ("" for the root).
  const u = new URL(url);
  if (u.origin !== SCOPE.origin || !u.pathname.startsWith(SCOPE.pathname)) return null;
  return u.pathname.slice(SCOPE.pathname.length);
}

function abs(path) {
  return new URL(path, SCOPE).toString();
}

function isEngine(u) {
  return (u.hostname === 'www.gstatic.com' && u.pathname.startsWith('/flutter-canvaskit/')) || u.hostname === 'fonts.gstatic.com';
}

function isDynamicApi(u) {
  return u.hostname.endsWith('.workers.dev') || u.hostname.includes('googleapis.com') || u.hostname.includes('firebaseapp.com');
}

async function putSafe(cacheName, key, res) {
  try {
    if (!res || !(res.ok || res.status === 0) || res.status === 206) return;
    if (res.type === 'opaque') return; // opaque responses waste quota
    const cache = await caches.open(cacheName);
    await cache.put(key, res);
  } catch (_) {}
}

async function fetchAndKeep(cacheName, url) {
  try {
    const res = await fetch(url, { cache: 'reload', credentials: 'same-origin' });
    if (res.ok) await putSafe(cacheName, url, res.clone());
    return res.ok;
  } catch (_) {
    return false;
  }
}

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    await Promise.all([
      ...CORE.map((p) => fetchAndKeep(p.endsWith('.js') || p.endsWith('.html') || p === './' || p.endsWith('.json') ? SHELL : RUNTIME, abs(p))),
      ...STATIC_PRECACHE.map((p) => fetchAndKeep(RUNTIME, abs(p))),
    ]);
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    const old = names.filter((n) => (n.startsWith('granth-shell-') && n !== SHELL) || (n.startsWith('granth-runtime-') && n !== RUNTIME));
    // Carry the files the last version had cached (fonts, CanvasKit …) into the new caches:
    // fresh from the network when possible, otherwise the old copy, so an update never
    // leaves the app unable to start offline.
    const runtime = await caches.open(RUNTIME);
    for (const name of old.filter((n) => n.startsWith('granth-runtime-'))) {
      try {
        const oldCache = await caches.open(name);
        for (const req of await oldCache.keys()) {
          if (await runtime.match(req)) continue;
          let res = null;
          try {
            res = await fetch(req.url, { cache: 'reload' });
            if (!res.ok) res = null;
          } catch (_) {}
          if (!res) res = await oldCache.match(req);
          if (res) await putSafe(RUNTIME, req, res);
        }
      } catch (_) {}
    }
    await Promise.all(old.map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.type === 'warm' && Array.isArray(data.urls)) {
    // Settings → "App offline करें": keep every app file this tab loaded.
    event.waitUntil((async () => {
      await Promise.all(CORE.map(async (p) => {
        const key = abs(p);
        const isShell = p.endsWith('.js') || p.endsWith('.html') || p === './' || p.endsWith('.json');
        const c = await caches.open(isShell ? SHELL : RUNTIME);
        if (!(await c.match(key))) await fetchAndKeep(isShell ? SHELL : RUNTIME, key);
      }));
      for (const url of data.urls.slice(0, 400)) {
        try {
          const u = new URL(url);
          const r = rel(url);
          if (r === null && !isEngine(u)) continue;
          if (r !== null && (STATIC_PAGES.test(r) || r.startsWith('api/') || r.startsWith('__/'))) continue;
          const name = r !== null && SHELL_FILES.includes(r) ? SHELL : RUNTIME;
          const c = await caches.open(name);
          if (await c.match(url)) continue;
          const res = await fetch(url, { mode: u.origin === SCOPE.origin ? 'same-origin' : 'cors' });
          await putSafe(name, url, res);
        } catch (_) {}
      }
    })());
  }
  if (data.type === 'skipWaiting') self.skipWaiting();
});

function withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error('timeout')), ms);
    promise.then((v) => { clearTimeout(t); resolve(v); }, (e) => { clearTimeout(t); reject(e); });
  });
}

// A cached full response answered as a 206 slice for a Range request (media elements).
async function rangeFrom(res, rangeHeader) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader || '');
  if (!m) return res;
  const buf = await res.arrayBuffer();
  const size = buf.byteLength;
  let start = m[1] === '' ? NaN : parseInt(m[1], 10);
  let end = m[2] === '' ? size - 1 : parseInt(m[2], 10);
  if (isNaN(start)) { start = Math.max(0, size - end); end = size - 1; }
  if (start >= size || start > end) {
    return new Response(null, { status: 416, headers: { 'Content-Range': 'bytes */' + size } });
  }
  end = Math.min(end, size - 1);
  const headers = new Headers(res.headers);
  headers.set('Content-Range', 'bytes ' + start + '-' + end + '/' + size);
  headers.set('Content-Length', String(end - start + 1));
  headers.set('Accept-Ranges', 'bytes');
  return new Response(buf.slice(start, end + 1), { status: 206, statusText: 'Partial Content', headers });
}

async function answerFromCache(request, cached) {
  const range = request.headers.get('range');
  return range ? rangeFrom(cached, range) : cached;
}

// Cache-First + background Stale-While-Revalidate:
// Serves the cached copy immediately (~10-20 ms) while silently refreshing from the network
// for the next open. On first visit (cache miss), awaits network with timeout fallback.
function staleWhileRevalidate(event, request, cacheName, key, opts) {
  const htmlOnly = opts && opts.htmlOnly;
  const fallbackKey = opts && opts.fallbackKey;
  const refresh = fetch(request, { cache: 'no-cache' })
    .then(async (res) => {
      if (res && res.ok && (!htmlOnly || (res.headers.get('content-type') || '').includes('text/html'))) {
        await putSafe(cacheName, key, res.clone());
      }
      return res;
    })
    .catch(() => null);

  return (async () => {
    const cache = await caches.open(cacheName);
    let hit = await cache.match(key, { ignoreSearch: true });
    if (!hit && fallbackKey) hit = await cache.match(fallbackKey, { ignoreSearch: true });
    if (hit) {
      if (event && event.waitUntil) event.waitUntil(refresh);
      return answerFromCache(request, hit);
    }
    try {
      const netRes = await withTimeout(refresh, NETWORK_TIMEOUT_MS);
      if (netRes) return netRes;
    } catch (_) {}
    const lateHit = await caches.match(key, { ignoreSearch: true });
    if (lateHit) return answerFromCache(request, lateHit);
    return fetch(request);
  })();
}

async function cacheFirst(request, cacheName) {
  const key = request.url;
  const hit = await caches.match(key, { ignoreVary: true });
  if (hit) return answerFromCache(request, hit);
  const range = request.headers.get('range');
  if (range) {
    // Fetch the whole file once (so it is kept), then answer the slice.
    try {
      const full = await fetch(key, { credentials: 'same-origin' });
      if (full.ok && full.status === 200) {
        await putSafe(cacheName, key, full.clone());
        return rangeFrom(full, range);
      }
    } catch (_) {}
    return fetch(request);
  }
  const res = await fetch(request);
  putSafe(cacheName, key, res.clone());
  return res;
}

function navigation(event, request, path) {
  // Static pages (about / privacy / terms / open): cache-first + background SWR.
  if (STATIC_PAGES.test(path)) {
    return staleWhileRevalidate(event, request, RUNTIME, request.url, { htmlOnly: true });
  }
  // The Flutter app (/, /index.html, /?id=…): instant cached index.html + background SWR.
  return staleWhileRevalidate(event, request, SHELL, abs('index.html'), {
    htmlOnly: true,
    fallbackKey: abs('./'),
  });
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  let url;
  try { url = new URL(request.url); } catch (_) { return; }

  // Offline page pictures (cross-origin proxy): the app's own cache first.
  if (MEDIA_PATH.test(url.pathname)) {
    event.respondWith((async () => {
      try {
        const c = await caches.open(MEDIA);
        const hit = await c.match(request.url);
        if (hit) return answerFromCache(request, hit);
      } catch (_) {}
      return fetch(request);
    })());
    return;
  }

  if (isEngine(url)) {
    event.respondWith(cacheFirst(request, RUNTIME));
    return;
  }

  if (isDynamicApi(url)) return; // Worker APIs & Google/Firebase APIs: never cached

  const path = rel(request.url);
  if (path === null) return; // other sites: untouched
  if (path === 'sw.js' || path.startsWith('api/') || path.startsWith('__/')) return; // Firebase Auth reserved URLs, APIs

  if (request.mode === 'navigate') {
    event.respondWith(navigation(event, request, path));
    return;
  }
  if (STATIC_PAGES.test(path)) {
    // Static page assets (e.g. about/logo.png): cache-first + background SWR.
    event.respondWith(staleWhileRevalidate(event, request, RUNTIME, request.url));
    return;
  }
  if (path === '' || SHELL_FILES.includes(path) || /\.part\.js$/.test(path)) {
    event.respondWith(staleWhileRevalidate(event, request, SHELL, path === '' ? abs('index.html') : abs(path)));
    return;
  }
  if (/^(assets|canvaskit|icons)\//.test(path) || /\.(png|jpg|jpeg|webp|svg|ico|ttf|otf|woff2?|wasm|mjs|js|m4a|mp3|json)$/i.test(path)) {
    event.respondWith(cacheFirst(request, RUNTIME));
  }
});
