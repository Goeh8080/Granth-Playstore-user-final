import '../util/io.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// `%PDF` at the start of a real PDF (optional UTF-8 BOM is tolerated).
bool isPdfBytes(List<int> bytes) {
  if (bytes.length < 4) return false;
  var i = 0;
  // UTF-8 BOM
  if (bytes.length >= 7 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) i = 3;
  return bytes.length - i >= 4 && bytes[i] == 0x25 && bytes[i + 1] == 0x50 && bytes[i + 2] == 0x44 && bytes[i + 3] == 0x46;
}

/// Official eBook app (com.satlokashram.ebook 1.0.3) MAX_READER_BYTES.
const int kEbookMaxBytes = 134217728;

/// Returned when the user cancels a book download (not an error to toast loudly).
const kEbookDownloadCancelled = 'डाउनलोड रद्द हो गया';

Dio ebookDio([Dio? dio]) =>
    dio ??
    Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      // Streaming a large PDF can take many minutes; do not time out a healthy transfer.
      receiveTimeout: Duration.zero,
      sendTimeout: const Duration(seconds: 20),
      followRedirects: true,
      validateStatus: (s) => s != null && s >= 200 && s < 300,
    ));

/// Download [url] to [dest], writing through [dest].part (streamed to disk, never
/// held whole in memory). Validates `%PDF` after the transfer. Returns a short
/// Hindi error, [kEbookDownloadCancelled] if [cancelToken] is cancelled, or null
/// on success. Corrupt/partial files are deleted. [onProgress] is 0..1 when the
/// server sends a total (throttled). This is only ever called from a user tap.
Future<String?> downloadEbookPdf({
  required String url,
  required File dest,
  void Function(double progress)? onProgress,
  CancelToken? cancelToken,
  Dio? dio,
}) async {
  final part = File('${dest.path}.part');
  var overLimit = false;
  var lastSent = -1.0;
  try {
    dest.parent.createSync(recursive: true);
    if (part.existsSync()) {
      try {
        part.deleteSync();
      } catch (_) {}
    }
    final token = cancelToken ?? CancelToken();
    await ebookDio(dio).download(url, part.path, cancelToken: token, onReceiveProgress: (n, total) {
      if ((total > 0 && total > kEbookMaxBytes) || n > kEbookMaxBytes) {
        overLimit = true;
        if (!token.isCancelled) token.cancel('limit');
        return;
      }
      if (onProgress == null) return;
      if (total > 0) {
        final p = (n / total).clamp(0.0, 1.0);
        if (p == 1.0 || lastSent < 0 || (p - lastSent).abs() >= 0.01) {
          lastSent = p;
          onProgress(p);
        }
      } else if (lastSent < 0) {
        lastSent = 0;
        onProgress(0);
      }
    });
    if (overLimit || (part.existsSync() && part.lengthSync() > kEbookMaxBytes)) {
      try {
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
      return 'पुस्तक आकार सीमा से बड़ी है';
    }
    if (!part.existsSync()) return 'PDF डाउनलोड नहीं हो पाई — इंटरनेट देखें';
    final raf = await part.open();
    late final Uint8List head;
    try {
      head = await raf.read(8);
    } finally {
      await raf.close();
    }
    if (!isPdfBytes(head)) {
      try {
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
      return 'फ़ाइल PDF नहीं है — बाद में फिर कोशिश करें';
    }
    if (dest.existsSync()) {
      try {
        dest.deleteSync();
      } catch (_) {}
    }
    await part.rename(dest.path);
    return null;
  } on DioException catch (e) {
    try {
      if (part.existsSync()) part.deleteSync();
    } catch (_) {}
    if (overLimit) return 'पुस्तक आकार सीमा से बड़ी है';
    if (e.type == DioExceptionType.cancel) return kEbookDownloadCancelled;
    if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout) {
      return 'समय समाप्त — इंटरनेट देखकर फिर कोशिश करें';
    }
    return 'PDF डाउनलोड नहीं हो पाई — इंटरनेट देखें';
  } catch (_) {
    try {
      if (part.existsSync()) part.deleteSync();
    } catch (_) {}
    return 'PDF डाउनलोड नहीं हो पाई — इंटरनेट देखें';
  }
}
