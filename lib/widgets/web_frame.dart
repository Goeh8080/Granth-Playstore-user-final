/// `<iframe>` view (PDFs, YouTube) for the web build; a plain placeholder elsewhere (never shown:
/// native screens use the WebView / pdf.js reader and the YouTube player instead).
library;

export 'web_frame_stub.dart' if (dart.library.js_interop) 'web_frame_web.dart';
