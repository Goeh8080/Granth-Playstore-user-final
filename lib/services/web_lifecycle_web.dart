import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

void Function() webLifecycleInstall({required void Function(bool visible) onVisibility, required void Function() onPageHide}) {
  final vis = ((web.Event _) {
    try {
      onVisibility(web.document.visibilityState != 'hidden');
    } catch (_) {}
  }).toJS;
  final hide = ((web.Event _) {
    try {
      onPageHide();
    } catch (_) {}
  }).toJS;
  final show = ((web.Event _) {
    try {
      onVisibility(web.document.visibilityState != 'hidden');
    } catch (_) {}
  }).toJS;
  web.document.addEventListener('visibilitychange', vis);
  web.window.addEventListener('pagehide', hide);
  web.window.addEventListener('pageshow', show);
  return () {
    web.document.removeEventListener('visibilitychange', vis);
    web.window.removeEventListener('pagehide', hide);
    web.window.removeEventListener('pageshow', show);
  };
}

/// `keepalive` lets the request finish after the page is gone; `credentials: 'omit'` keeps the
/// Worker's `Access-Control-Allow-Origin: *` valid (never cookies).
Future<int?> webKeepalivePost(String url, String body, Map<String, String> headers) async {
  try {
    final h = web.Headers();
    headers.forEach((k, v) => h.append(k, v));
    final res = await web.window
        .fetch(
          url.toJS,
          web.RequestInit(method: 'POST', body: body.toJS, headers: h, keepalive: true, credentials: 'omit', mode: 'cors'),
        )
        .toDart
        .timeout(const Duration(seconds: 4));
    return res.status;
  } catch (_) {
    return null;
  }
}

bool webBeacon(String url, String body) {
  try {
    return web.window.navigator.sendBeacon(url, web.Blob([body.toJS].toJS, web.BlobPropertyBag(type: 'text/plain;charset=UTF-8')) as JSAny);
  } catch (_) {
    return false;
  }
}
