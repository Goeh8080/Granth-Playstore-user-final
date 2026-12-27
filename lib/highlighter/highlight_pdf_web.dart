import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../services/file_actions.dart';
import '../state/toast.dart';

const _dbName = 'granth_pending_highlight_pdf';

/// The highlighter page as shipped in the web build (Flutter assets live under assets/).
String _pageUrl(bool autoload) {
  final base = web.document.querySelector('base')?.getAttribute('href') ?? '/';
  final u = Uri.parse(web.window.location.href).resolve(base).resolve('assets/assets/highlighter/index.html');
  return autoload ? '$u?autoload=1' : '$u';
}

/// Opens a blank tab inside the tap itself so the browser does not block it later.
Object? prepareHighlightTab() {
  try {
    return web.window.open('about:blank', '_blank');
  } catch (_) {
    return null;
  }
}

void _go(Object? tab, String url) {
  if (tab.isA<web.Window>()) {
    final w = tab as web.Window;
    if (!w.closed) {
      w.location.href = url;
      return;
    }
  }
  web.window.open(url, '_blank');
}

void _close(Object? tab) {
  try {
    if (tab.isA<web.Window>()) (tab as web.Window).close();
  } catch (_) {}
}

Future<void> _putPending(Uint8List bytes, String name) {
  final done = Completer<void>();
  final req = web.window.indexedDB.open(_dbName, 1);
  req.onupgradeneeded = ((web.Event _) {
    final db = req.result as web.IDBDatabase;
    if (!db.objectStoreNames.contains('pdf')) db.createObjectStore('pdf');
  }).toJS;
  req.onerror = ((web.Event _) {
    if (!done.isCompleted) done.completeError(StateError('idb open'));
  }).toJS;
  req.onsuccess = ((web.Event _) {
    try {
      final db = req.result as web.IDBDatabase;
      final tx = db.transaction('pdf'.toJS, 'readwrite');
      final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'application/pdf'));
      final rec = <String, JSAny?>{
        'blob': blob,
        'name': name.toJS,
        'type': 'application/pdf'.toJS,
        'at': DateTime.now().millisecondsSinceEpoch.toJS,
      }.jsify();
      tx.objectStore('pdf').put(rec, 'pending'.toJS);
      tx.oncomplete = ((web.Event _) {
        db.close();
        if (!done.isCompleted) done.complete();
      }).toJS;
      tx.onerror = ((web.Event _) {
        db.close();
        if (!done.isCompleted) done.completeError(StateError('idb put'));
      }).toJS;
    } catch (e) {
      if (!done.isCompleted) done.completeError(e);
    }
  }).toJS;
  return done.future.timeout(const Duration(seconds: 8));
}

/// Web: stores the PDF in IndexedDB (same origin) and opens the highlighter with ?autoload=1.
Future<void> openHighlightPdf({Uint8List? pdf, String name = 'granth.pdf', Object? tab}) async {
  tab ??= prepareHighlightTab();
  if (pdf == null || pdf.isEmpty) {
    _go(tab, _pageUrl(false));
    return;
  }
  try {
    await _putPending(pdf, name);
    _go(tab, _pageUrl(true));
  } catch (_) {
    _go(tab, _pageUrl(false));
    Toast.show('PDF अपने-आप लोड नहीं हो सकी — Highlight PDF में फ़ाइल चुनें');
  }
}

Future<void> openHighlightPdfFile(String path, String name) async {
  final tab = prepareHighlightTab();
  try {
    final bytes = await FileActionsBytes.read(path);
    if (bytes.isEmpty) {
      _close(tab);
      Toast.show('PDF नहीं मिली');
      return;
    }
    await openHighlightPdf(pdf: bytes, name: name, tab: tab);
  } catch (_) {
    _close(tab);
    Toast.show('Highlight PDF नहीं खुल सका');
  }
}
