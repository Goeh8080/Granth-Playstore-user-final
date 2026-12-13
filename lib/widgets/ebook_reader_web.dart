import 'package:material_ui/material_ui.dart';

import '../screens/bhakti_bodh.dart' show GurujiBook;
import '../services/file_actions.dart';
import '../services/original_pdf.dart';
import '../theme/colors.dart';
import 'web_frame.dart';

/// Web build reader: the PDF opens straight from the network inside the page (the browser's own
/// PDF viewer in an iframe). Nothing is downloaded or saved. "नए टैब में खोलें" is the fallback for
/// browsers that do not show PDFs in a frame (some phones).
class WebPdfReader extends StatelessWidget {
  const WebPdfReader({super.key, required this.book});
  final GurujiBook book;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GColors.cream,
      appBar: AppBar(
        backgroundColor: GColors.cream,
        title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 16, weight: FontWeight.w700, color: GColors.maroon)),
        actions: [
          TextButton(
            key: const ValueKey('pdf-new-tab'),
            onPressed: book.hasWebUrl ? () => FileActions.openUrl(book.url) : null,
            child: Text('नए टैब में खोलें', style: GText.sans(size: 13, color: GColors.maroon)),
          ),
        ],
      ),
      body: book.hasWebUrl ? WebFrame(url: webPdfFrameUrl(book.url, mobile: isMobileBrowser()), viewType: 'pdf-${book.url.hashCode}') : const Center(child: Text('PDF का लिंक नहीं मिला')),
    );
  }
}
