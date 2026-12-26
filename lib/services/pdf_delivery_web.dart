library;

import 'dart:async';

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String _blobUrl(Uint8List bytes, String mime) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  return web.URL.createObjectURL(blob);
}

/// Real browser download: Blob + `<a download="name">`.
bool webDownloadBytes(Uint8List bytes, String name, String mime) {
  try {
    final url = _blobUrl(bytes, mime);
    final a = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    a.style.display = 'none';
    web.document.body?.append(a);
    a.click();
    a.remove();
    // Give the browser time to start the download before the Blob URL goes away.
    Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
    return true;
  } catch (_) {
    return false;
  }
}

Object? webOpenBlankTab() {
  try {
    return web.window.open('about:blank', '_blank');
  } catch (_) {
    return null;
  }
}

/// Shows the PDF in [tab] (the browser's own PDF viewer, with its download / save buttons).
/// Without a tab it falls back to a new tab opened now.
bool webShowBytesInTab(Object? tab, Uint8List bytes, String mime) {
  try {
    final url = _blobUrl(bytes, mime);
    if (tab.isA<web.Window>()) {
      (tab as web.Window).location.href = url;
      return true;
    }
    return web.window.open(url, '_blank') != null;
  } catch (_) {
    return false;
  }
}

void webCloseTab(Object? tab) {
  try {
    if (tab.isA<web.Window>()) (tab as web.Window).close();
  } catch (_) {}
}
