/// Original PDF links of the catalog (Granth "granthURL", admin granth_pdfs, Guruji's books).
///
/// Dec 13 root cause of "Original PDF does not open": most catalog links are archive.org
/// *details* pages (https://archive.org/details/ID/page/n7/mode/1up), i.e. an HTML page and
/// not a PDF. The app downloaded that HTML, the %PDF check failed and the user only saw
/// "फ़ाइल PDF नहीं है". These links now open in-app in archive.org's own book reader
/// (https://archive.org/embed/ID), which streams page by page (fast on 4G, no 100 MB download).
library;

final RegExp _archiveId = RegExp(r'^[A-Za-z0-9._-]{1,200}$');

/// The archive.org item id of a details / embed / download / stream link, else null.
String? archiveOrgId(String? url) {
  final u = Uri.tryParse((url ?? '').trim());
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return null;
  final host = u.host.toLowerCase();
  if (host != 'archive.org' && host != 'www.archive.org' && host != 'm.archive.org') return null;
  final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segs.length < 2 || !const {'details', 'embed', 'stream'}.contains(segs.first)) return null;
  final id = segs[1];
  return _archiveId.hasMatch(id) ? id : null;
}

/// What the in-app viewer should load for [url]: archive.org items open in the embeddable book
/// reader; anything else is returned unchanged.
String originalPdfViewUrl(String url) {
  final id = archiveOrgId(url);
  return id == null ? url.trim() : 'https://archive.org/embed/$id';
}

/// True when [url] is a direct file the pdf.js reader can download (not an HTML page).
bool isDirectPdfUrl(String url) {
  if (archiveOrgId(url) != null) return false;
  final u = Uri.tryParse(url.trim());
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return false;
  return u.path.toLowerCase().endsWith('.pdf');
}

/// Dec 19 (t731u): Guruji's books downloaded instead of opening on the web. A raw PDF inside an
/// iframe is handed to the browser's download manager whenever inline PDF viewing is off or
/// unavailable (Chrome "Download PDF files", Android browsers, in-app browsers), and the PDF host
/// sends no CORS headers, so pdf.js in the page cannot fetch it either. Every direct PDF on the web
/// now opens in the Google Docs viewer (an HTML page that draws the PDF inline on desktop and
/// mobile alike), so the book is read inside the web app and nothing is downloaded.
String webPdfFrameUrl(String url, {bool mobile = false}) {
  final id = archiveOrgId(url);
  if (id != null) return 'https://archive.org/embed/$id';
  return 'https://docs.google.com/gview?embedded=1&url=${Uri.encodeComponent(url.trim())}';
}
