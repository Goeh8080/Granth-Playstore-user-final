/// `path_provider` on Android / Windows; in-memory folders in the web build (see web_io.dart).
library;

export 'package:path_provider/path_provider.dart' if (dart.library.js_interop) 'web_path_provider.dart';
