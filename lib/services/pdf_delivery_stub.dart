library;

import 'dart:typed_data';

bool webDownloadBytes(Uint8List bytes, String name, String mime) => false;

/// A blank tab opened synchronously inside the tap (before any await), so the browser does
/// not block it as a popup. Null off the web.
Object? webOpenBlankTab() => null;

bool webShowBytesInTab(Object? tab, Uint8List bytes, String mime) => false;

void webCloseTab(Object? tab) {}
