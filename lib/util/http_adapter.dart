/// Tunes Dio's HTTP client on Android / Windows (connection pool); the browser manages its own.
library;

export 'http_adapter_native.dart' if (dart.library.js_interop) 'http_adapter_web.dart';
