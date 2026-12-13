import '../util/io.dart';

import 'device_profile.dart';
import 'native_bridge.dart';
import 'storage.dart';

/// Cached JPEG of a rendered PDF page (and the page-1 cover used in the book list).
class PdfPages {
  PdfPages._();

  static Directory get _root => Directory('${Store.I.root.path}/ebooks');
  static File pageFile(String bookFile, int page) => File('${_root.path}/pages/$bookFile/${page + 1}.jpg');
  static File coverFile(String bookFile) => File('${_root.path}/covers/$bookFile.jpg');

  static Future<int> count(String pdfPath) async => await NativeBridge.pdfPageCount(pdfPath) ?? 0;

  static Future<File?> render(String pdfPath, String bookFile, int page, {int? maxSide, bool asCover = false}) async {
    maxSide ??= asCover ? 400 : DeviceProfile.I.ebookMaxSide;
    final out = asCover ? coverFile(bookFile) : pageFile(bookFile, page);
    if (out.existsSync() && out.lengthSync() > 800) return out;
    out.parent.createSync(recursive: true);
    final ok = await NativeBridge.renderPdfPage(path: pdfPath, page: page, out: out.path, maxSide: maxSide);
    return ok && out.existsSync() ? out : null;
  }
}
