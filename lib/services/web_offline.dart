/// Web "App offline करें": page pictures in the browser's Cache Storage (served by `web/sw.js`).
/// On Android / Windows / tests this is a no-op stub.
library;

export 'web_offline_logic.dart';
export 'web_offline_stub.dart' if (dart.library.js_interop) 'web_offline_web.dart';
