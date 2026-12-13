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

/// Mobile browsers do not draw PDFs inside an iframe (Android Chrome shows a blank / download
/// box). There the web build uses the Google Docs viewer, which renders any public PDF.
String webPdfFrameUrl(String url, {required bool mobile}) {
  final id = archiveOrgId(url);
  if (id != null) return 'https://archive.org/embed/$id';
  if (!mobile) return url;
  return 'https://docs.google.com/gview?embedded=1&url=${Uri.encodeComponent(url)}';
}
