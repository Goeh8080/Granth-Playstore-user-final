/// Browser page lifecycle for usage tracking (web only; no-op elsewhere): tab hidden / shown,
/// `pagehide`, and a "last words" POST that survives the page closing.
library;

export 'web_lifecycle_stub.dart' if (dart.library.js_interop) 'web_lifecycle_web.dart';
