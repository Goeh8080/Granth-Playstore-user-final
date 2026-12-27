import 'dart:typed_data';

import '../services/file_actions.dart';
import '../state/toast.dart';
import 'highlighter_launcher.dart';

/// Call synchronously from the tap (web needs the click; native ignores [tab]).
Object? prepareHighlightTab() => null;

/// Android / Windows: the local highlighter server hands the PDF to the page (?autoload=1).
/// Without [pdf] the highlighter opens empty.
Future<void> openHighlightPdf({Uint8List? pdf, String name = 'granth.pdf', Object? tab}) async {
  if (pdf == null || pdf.isEmpty) return HighlighterLauncher.openEmpty();
  return HighlighterLauncher.openWithPdf(pdf, name);
}

/// Reads a generated PDF file and opens it in the highlighter.
Future<void> openHighlightPdfFile(String path, String name) async {
  try {
    final bytes = await FileActionsBytes.read(path);
    if (bytes.isEmpty) {
      Toast.show('PDF नहीं मिली');
      return;
    }
    await openHighlightPdf(pdf: bytes, name: name);
  } catch (_) {
    Toast.show('Highlight PDF नहीं खुल सका');
  }
}
