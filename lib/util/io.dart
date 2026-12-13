/// `dart:io` on Android / Windows (and in tests); an in-memory stand-in in the web build.
///
/// Shared code imports this instead of `dart:io` so the same sources compile with dart2js.
/// Native behaviour is unchanged: [native_io.dart] re-exports the real `dart:io`.
library;

export 'native_io.dart' if (dart.library.js_interop) 'web_io.dart';
