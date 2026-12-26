/// Browser download / new-tab view of a PDF held in memory (web build). Native builds never
/// call these (they save to Downloads / open the system viewer), so the stubs return false.
library;

export 'pdf_delivery_stub.dart' if (dart.library.js_interop) 'pdf_delivery_web.dart';
