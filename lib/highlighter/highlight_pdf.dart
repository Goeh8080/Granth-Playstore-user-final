/// Highlight PDF hand-off: opens the Photo Highlighter with a PDF the app generated
/// (Granth / Topic / Pramaan / Tatv AI) already loaded.
library;

export 'highlight_pdf_io.dart' if (dart.library.js_interop) 'highlight_pdf_web.dart';
