/// zlib (PDF Flate streams): `dart:io` on Android / Windows / tests, the pure-Dart codec from
/// `package:archive` in the web build (browsers have no `dart:io`).
library;

export 'zlib_native.dart' if (dart.library.js_interop) 'zlib_web.dart';
