import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart' show kAdminBase;
import 'firebase_bridge.dart';
import 'storage.dart';

/// Client rules for the dashboard feedback form. See
/// `/workspace/chatgpt-relay/dec5_feedback_contract.md`.
const kFeedbackMaxBytes = 5 * 1024 * 1024;
const kFeedbackMaxSide = 1920;
const kFeedbackEndpointPath = '/feedback';

String feedbackEndpoint([String? base]) {
  final b = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), '');
  return '$b$kFeedbackEndpointPath';
}

enum FeedbackImageKind { png, jpeg }

class FeedbackImageError implements Exception {
  const FeedbackImageError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Extension (`.png` / `.jpg` / `.jpeg`) AND magic bytes must both match.
/// Rejects php, zip, svg, gif, webp, html, etc.
FeedbackImageKind inspectFeedbackImage({required String name, required List<int> bytes, int maxBytes = kFeedbackMaxBytes}) {
  if (bytes.isEmpty) throw const FeedbackImageError('फ़ोटो खाली है');
  if (bytes.length > maxBytes) throw const FeedbackImageError('फ़ोटो 5 MB से छोटी होनी चाहिए');
  final ext = extensionOf(name);
  final kind = kindFromMagic(bytes);
  if (kind == null) throw const FeedbackImageError('केवल PNG या JPEG फ़ोटो भेजें');
  if (ext == null) throw const FeedbackImageError('केवल .png, .jpg या .jpeg फ़ोटो भेजें');
  if (kind == FeedbackImageKind.png && ext != '.png') {
    throw const FeedbackImageError('फ़ोटो का प्रकार और एक्सटेंशन मेल नहीं खाते');
  }
  if (kind == FeedbackImageKind.jpeg && ext != '.jpg' && ext != '.jpeg') {
    throw const FeedbackImageError('फ़ोटो का प्रकार और एक्सटेंशन मेल नहीं खाते');
  }
  return kind;
}

String? extensionOf(String name) {
  final base = name.split(RegExp(r'[\\/]')).last.toLowerCase();
  final dot = base.lastIndexOf('.');
  if (dot <= 0 || dot == base.length - 1) return null;
  final ext = base.substring(dot);
  if (ext == '.png' || ext == '.jpg' || ext == '.jpeg') return ext;
  return null;
}

FeedbackImageKind? kindFromMagic(List<int> bytes) {
  if (bytes.length >= 4 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
    return FeedbackImageKind.png;
  }
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return FeedbackImageKind.jpeg;
  }
  return null;
}

/// Re-encode and shrink before upload. PNG stays PNG (alpha preserved); JPEG stays JPEG.
/// Oversized sides are reduced to [kFeedbackMaxSide].
Future<({File file, String filename, String mime})> compressFeedbackImage(File src, {Directory? outDir, int maxSide = kFeedbackMaxSide}) async {
  final raw = await src.readAsBytes();
  final kind = inspectFeedbackImage(name: src.path, bytes: raw);
  final decoded = img.decodeImage(Uint8List.fromList(raw));
  if (decoded == null) throw const FeedbackImageError('फ़ोटो पढ़ी नहीं जा सकी');
  var out = decoded;
  final side = out.width > out.height ? out.width : out.height;
  if (side > maxSide) {
    out = img.copyResize(out, width: out.width >= out.height ? maxSide : null, height: out.height > out.width ? maxSide : null, interpolation: img.Interpolation.linear);
  }
  late final List<int> encoded;
  late final String filename;
  late final String mime;
  if (kind == FeedbackImageKind.png) {
    encoded = img.encodePng(out, level: 6);
    filename = 'feedback.png';
    mime = 'image/png';
  } else {
    encoded = img.encodeJpg(out, quality: 82);
    filename = 'feedback.jpg';
    mime = 'image/jpeg';
  }
  final dir = outDir ?? Directory('${(await getTemporaryDirectory()).path}/feedback');
  dir.createSync(recursive: true);
  final f = File('${dir.path}/$filename');
  await f.writeAsBytes(encoded, flush: true);
  return (file: f, filename: filename, mime: mime);
}

class FeedbackDraft {
  const FeedbackDraft({this.name = '', this.message = '', this.rating = 0, this.imagePath});
  final String name, message;
  final int rating;
  final String? imagePath;

  bool get isEmpty => name.trim().isEmpty && message.trim().isEmpty && rating == 0 && (imagePath == null || imagePath!.isEmpty);

  Map<String, Object?> toJson() => {'name': name, 'message': message, 'rating': rating, if (imagePath != null && imagePath!.isNotEmpty) 'imagePath': imagePath};

  static FeedbackDraft fromJson(Object? j) {
    if (j is! Map) return const FeedbackDraft();
    final name = j['name'] is String ? j['name'] as String : '';
    final message = j['message'] is String ? j['message'] as String : '';
    final rating = j['rating'] is int ? j['rating'] as int : int.tryParse('${j['rating'] ?? ''}') ?? 0;
    final imagePath = j['imagePath'] is String ? j['imagePath'] as String : null;
    return FeedbackDraft(name: name, message: message, rating: rating.clamp(0, 5), imagePath: imagePath);
  }
}

/// Dashboard feedback client. A failed submit never clears the draft.
class FeedbackClient {
  FeedbackClient({Dio? dio, String? base, this.storeKey = kDraftKey, FirebaseBridge? auth, this.now})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 30),
              validateStatus: (s) => s != null && s >= 200 && s < 300,
            )),
        _url = feedbackEndpoint(base),
        _auth = auth ?? FirebaseBridge.I;

  static const kDraftKey = 'feedback-draft';
  static FeedbackClient I = FeedbackClient();

  final Dio _dio;
  final String _url;
  final String storeKey;
  final FirebaseBridge _auth;
  final DateTime Function()? now;

  FeedbackDraft loadDraft() {
    try {
      final raw = Store.I.getString(storeKey);
      if (raw == null || raw.isEmpty) return const FeedbackDraft();
      return FeedbackDraft.fromJson(jsonDecode(raw));
    } catch (_) {
      return const FeedbackDraft();
    }
  }

  Future<void> saveDraft(FeedbackDraft d) async {
    if (d.isEmpty) {
      await Store.I.setString(storeKey, '');
      return;
    }
    await Store.I.setString(storeKey, jsonEncode(d.toJson()));
  }

  Future<void> clearDraft() => Store.I.setString(storeKey, '');

  String prefillName() {
    final n = _auth.account?.name.trim() ?? '';
    return n;
  }

  String? uid() {
    try {
      return _auth.uid;
    } catch (_) {
      return null;
    }
  }

  Future<String?> idToken() async {
    try {
      return await _auth.idToken();
    } catch (_) {
      return null;
    }
  }

  /// Validate and send. On failure the draft is kept (caller should have saved it).
  /// Returns null on success, a Hindi error otherwise.
  Future<String?> submit({
    required String name,
    required String message,
    required int rating,
    File? image,
    String? appVersion,
  }) async {
    final n = name.trim();
    final m = message.trim();
    if (n.isEmpty) return 'कृपया अपना नाम लिखें';
    if (m.isEmpty) return 'कृपया अपना संदेश लिखें';
    if (rating < 1 || rating > 5) return 'कृपया 1 से 5 तक रेटिंग दें';
    File? compressed;
    String? filename;
    if (image != null) {
      try {
        if (!image.existsSync()) return 'फ़ोटो नहीं मिली — फिर से चुनें';
        final packed = await compressFeedbackImage(image);
        compressed = packed.file;
        filename = packed.filename;
      } on FeedbackImageError catch (e) {
        return e.message;
      } catch (_) {
        return 'फ़ोटो तैयार नहीं हो सकी';
      }
    }
    try {
      final ver = appVersion ?? await () async {
        final info = await PackageInfo.fromPlatform();
        return info.buildNumber.isEmpty ? info.version : '${info.version}+${info.buildNumber}';
      }();
      final uidVal = uid();
      final token = await idToken();
      final map = <String, dynamic>{
        'name': n,
        'message': m,
        'rating': '$rating',
        'app_version': ver,
        if (uidVal != null && uidVal.isNotEmpty) 'uid': uidVal,
      };
      if (compressed != null) {
        map['image'] = await MultipartFile.fromFile(compressed.path, filename: filename);
      }
      final headers = <String, dynamic>{};
      if (token != null && token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
      await _dio.post(_url, data: FormData.fromMap(map), options: Options(headers: headers));
      await clearDraft();
      return null;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout) {
        return 'समय समाप्त — ड्राफ़्ट सुरक्षित है, बाद में फिर भेजें';
      }
      final code = e.response?.statusCode;
      if (code != null) return 'भेज नहीं सके (त्रुटि $code) — ड्राफ़्ट सुरक्षित है';
      return 'सर्वर उपलब्ध नहीं — ड्राफ़्ट सुरक्षित है, बाद में फिर भेजें';
    } catch (_) {
      return 'भेज नहीं सके — ड्राफ़्ट सुरक्षित है, बाद में फिर भेजें';
    }
  }
}
