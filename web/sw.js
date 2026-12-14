/* Granth-Prabandhan web app — offline service worker (Dec 14, 2026).
 *
 * - App shell (index.html, flutter_bootstrap.js, main.dart.js, version.json, manifest.json):
 *   network first (6 s), cached copy when there is no internet. Updates show up on the next
 *   online start because these are always asked from the network first.
 * - Assets, fonts, icons, CanvasKit (local or www.gstatic.com), fonts.gstatic.com: cache first.
 * - Page pictures saved by Settings → "App offline करें" (Cache "granth-media-v1", written by the
 *   app): served from that cache first, otherwise from the network (never cached here).
 * - Range requests (audio / video, e.g. the bundled मंगलाचरण) are answered from the cache
 *   with 206 slices, so Safari and Chrome both play them offline.
 * - Static pages /about/, /privacy/, /terms/ and verification files are never replaced by the
 *   app's index.html.
 * - API, login (Firebase / Google), analytics and every other request: not touched.
 *
 * BUILD is stamped by CI (.github/workflows/android-apk.yml, web job) with the commit, so every
 * release is a new worker: its caches start fresh and the old ones are removed on activate.
 */
'use strict';

const BUILD = '__GRANTH_BUILD__';
const SHELL = 'granth-shell-' + BUILD;
const RUNTIME = 'granth-runtime-' + BUILD;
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

const SCOPE = new URL(self.registration ? self.registration.scope : self.location.href);
const SHELL_FILES = ['index.html', 'flutter_bootstrap.js', 'main.dart.js', 'version.json', 'manifest.json'];
const STATIC_PAGES = /^(about|privacy|terms)(\/|$)|^\.well-known\/|^google[0-9a-z_-]*\.html$|^sw\.js$/i;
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
    await Promise.all(CORE.map((p) => fetchAndKeep(p.endsWith('.js') || p.endsWith('.html') || p === './' || p.endsWith('.json') ? SHELL : RUNTIME, abs(p))));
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
          if (r !== null && (STATIC_PAGES.test(r) || r.startsWith('api/'))) continue;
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

// Network first: a slow network (> 6 s) falls back to the cached copy when there is one,
// otherwise keeps waiting for the network. No internet → cached copy.
async function raceNetwork(net, cached) {
  try {
    return await withTimeout(net, NETWORK_TIMEOUT_MS);
  } catch (e) {
    const hit = await cached();
    if (hit) return hit;
    return net;
  }
}

function networkFirst(request, key) {
  const net = fetch(request, { cache: 'no-cache' });
  net.then((res) => { if (res.ok) putSafe(SHELL, key, res.clone()); }).catch(() => {});
  return raceNetwork(net, () => caches.match(key, { ignoreSearch: true }));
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

function navigation(request, path) {
  // Static pages (about / privacy / terms): network first, their own cached copy offline.
  if (STATIC_PAGES.test(path)) {
    const net = fetch(request);
    net.then((res) => { if (res.ok) putSafe(RUNTIME, request.url, res.clone()); }).catch(() => {});
    return raceNetwork(net, () => caches.match(request.url, { ignoreSearch: true }));
  }
  // The Flutter app (/, /index.html, /open?id=…): one index.html.
  const indexKey = abs('index.html');
  const net = fetch(request);
  net.then((res) => {
    if (res.ok && (res.headers.get('content-type') || '').includes('text/html')) putSafe(SHELL, indexKey, res.clone());
  }).catch(() => {});
  return raceNetwork(net, async () => (await caches.match(indexKey)) || (await caches.match(abs('./'))));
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

  const path = rel(request.url);
  if (path === null) return; // other sites: untouched
  if (path === 'sw.js' || path.startsWith('api/') || path.startsWith('__/')) return; // Firebase reserved URLs, APIs

  if (request.mode === 'navigate') {
    event.respondWith(navigation(request, path));
    return;
  }
  if (STATIC_PAGES.test(path)) {
    // logo.png etc. of the static pages: network first, cached copy offline.
    event.respondWith(fetch(request).then((res) => { putSafe(RUNTIME, request.url, res.clone()); return res; })
      .catch(() => caches.match(request.url).then((hit) => hit || Response.error())));
    return;
  }
  if (path === '' || SHELL_FILES.includes(path) || /\.part\.js$/.test(path)) {
    event.respondWith(networkFirst(request, path === '' ? abs('index.html') : abs(path)));
    return;
  }
  if (/^(assets|canvaskit|icons)\//.test(path) || /\.(png|jpg|jpeg|webp|svg|ico|ttf|otf|woff2?|wasm|mjs|js|m4a|mp3|json)$/i.test(path)) {
    event.respondWith(cacheFirst(request, RUNTIME));
  }
});
