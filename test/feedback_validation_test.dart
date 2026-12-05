import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/ebook_download.dart';
import 'package:granthprabandhan/services/feedback.dart';
import 'package:image/image.dart' as img;

import 'helpers.dart';

Uint8List _png({int w = 8, int h = 8}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p.r = 200;
    p.g = 40;
    p.b = 40;
    p.a = 255;
  }
  return Uint8List.fromList(img.encodePng(im));
}

Uint8List _jpg({int w = 8, int h = 8}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p.r = 40;
    p.g = 80;
    p.b = 200;
    p.a = 255;
  }
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

void main() {
  setUp(() async {
    await setUpApp();
  });

  test('accepts PNG and JPEG when extension matches magic bytes', () {
    expect(inspectFeedbackImage(name: 'shot.png', bytes: _png()), FeedbackImageKind.png);
    expect(inspectFeedbackImage(name: 'shot.JPG', bytes: _jpg()), FeedbackImageKind.jpeg);
    expect(inspectFeedbackImage(name: 'shot.jpeg', bytes: _jpg()), FeedbackImageKind.jpeg);
    expect(kindFromMagic(_png()), FeedbackImageKind.png);
    expect(kindFromMagic(_jpg()), FeedbackImageKind.jpeg);
  });

  test('rejects php, zip, svg, gif, html, and extension/magic mismatches', () {
    void bad(String name, List<int> bytes) {
      expect(() => inspectFeedbackImage(name: name, bytes: bytes), throwsA(isA<FeedbackImageError>()));
    }

    bad('x.php', [0x3C, 0x3F, 0x70, 0x68, 0x70]); // <?php
    bad('x.zip', [0x50, 0x4B, 0x03, 0x04]);
    bad('x.svg', '<svg xmlns="http://www.w3.org/2000/svg"></svg>'.codeUnits);
    bad('x.gif', [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
    bad('x.html', '<!doctype html>'.codeUnits);
    bad('x.webp', [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]);
    bad('evil.php.png', [0x3C, 0x3F, 0x70, 0x68, 0x70]);
    // magic vs extension mismatch
    bad('shot.jpg', _png());
    bad('shot.png', _jpg());
    bad('shot.bmp', _png());
  });

  test('rejects oversize originals (5 MB cap)', () {
    final big = Uint8List(kFeedbackMaxBytes + 1);
    big[0] = 0xFF;
    big[1] = 0xD8;
    big[2] = 0xFF;
    expect(() => inspectFeedbackImage(name: 'big.jpg', bytes: big), throwsA(isA<FeedbackImageError>()));
  });

  test('re-encodes and shrinks before upload', () async {
    final dir = Directory.systemTemp.createTempSync('fb-img');
    addTearDown(() => dir.deleteSync(recursive: true));
    final src = File('${dir.path}/in.png')..writeAsBytesSync(_png(w: 400, h: 200));
    final out = await compressFeedbackImage(src, outDir: Directory('${dir.path}/out'), maxSide: 100);
    expect(out.filename, 'feedback.png');
    expect(out.mime, 'image/png');
    expect(out.file.existsSync(), isTrue);
    final decoded = img.decodeImage(out.file.readAsBytesSync())!;
    expect(decoded.width, 100);
    expect(decoded.height, 50);
    expect(kindFromMagic(out.file.readAsBytesSync()), FeedbackImageKind.png);
  });

  test('failed submit keeps the draft', () async {
    final adapter = _FailAdapter();
    final client = FeedbackClient(dio: Dio()..httpClientAdapter = adapter, base: 'https://example.test');
    await client.saveDraft(const FeedbackDraft(name: 'राम', message: 'सुझाव', rating: 4));
    final err = await client.submit(name: 'राम', message: 'सुझाव', rating: 4, appVersion: '1.0.0+2');
    expect(err, isNotNull);
    expect(err, contains('ड्राफ़्ट'));
    final d = client.loadDraft();
    expect(d.name, 'राम');
    expect(d.message, 'सुझाव');
    expect(d.rating, 4);
  });

  test('PDF magic-bytes helper accepts %PDF and rejects other files', () {
    expect(isPdfBytes('%PDF-1.4'.codeUnits), isTrue);
    expect(isPdfBytes([0xEF, 0xBB, 0xBF, 0x25, 0x50, 0x44, 0x46, 0x2D]), isTrue);
    expect(isPdfBytes([0x89, 0x50, 0x4E, 0x47]), isFalse);
    expect(isPdfBytes([0x50, 0x4B, 0x03, 0x04]), isFalse);
    expect(isPdfBytes('<?php'.codeUnits), isFalse);
  });

  test('feedbackEndpoint uses the agreed Worker path', () {
    expect(feedbackEndpoint(), 'https://granth-admin.vedpuran8090.workers.dev/feedback');
  });

  test('name is optional; message and rating are required and length-capped', () async {
    expect(await FeedbackClient(dio: Dio()..httpClientAdapter = _FailAdapter(), base: 'https://example.test').submit(name: '', message: '', rating: 5, appVersion: '1.0.0+2'), 'कृपया अपना संदेश लिखें');
    expect(await FeedbackClient(dio: Dio()..httpClientAdapter = _FailAdapter(), base: 'https://example.test').submit(name: '', message: 'x' * 2001, rating: 5, appVersion: '1.0.0+2'), 'संदेश 2000 अक्षरों से छोटा लिखें');
    expect(await FeedbackClient(dio: Dio()..httpClientAdapter = _FailAdapter(), base: 'https://example.test').submit(name: 'n' * 81, message: 'ok', rating: 5, appVersion: '1.0.0+2'), 'नाम 80 अक्षरों से छोटा लिखें');
    expect(await FeedbackClient(dio: Dio()..httpClientAdapter = _FailAdapter(), base: 'https://example.test').submit(name: '', message: 'ok', rating: 0, appVersion: '1.0.0+2'), 'कृपया 1 से 5 तक रेटिंग दें');
  });

  test('maps live Worker error codes to Hindi; no 401', () {
    expect(feedbackErrorMessage(status: 415, body: {'error': 'unsupported_image'}), 'केवल PNG या JPEG फ़ोटो भेजें');
    expect(feedbackErrorMessage(status: 413, body: {'error': 'image_too_large'}), 'फ़ोटो 5 MB से छोटी होनी चाहिए');
    expect(feedbackErrorMessage(status: 413, body: {'error': 'too_large'}), 'फ़ाइल बहुत बड़ी है — ड्राफ़्ट सुरक्षित है');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'missing_message'}), 'कृपया अपना संदेश लिखें');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'message_too_long'}), 'संदेश 2000 अक्षरों से छोटा लिखें');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'name_too_long'}), 'नाम 80 अक्षरों से छोटा लिखें');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'bad_rating'}), 'कृपया 1 से 5 तक रेटिंग दें');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'bad_field'}), 'कुछ जानकारी गलत है — जाँच कर फिर भेजें');
    expect(feedbackErrorMessage(status: 422, body: {'error': 'bad_image'}), 'फ़ोटो सही नहीं है — PNG या JPEG चुनें');
    expect(feedbackErrorMessage(status: 429, body: {'error': 'rate_limited'}, retryAfter: '120'), contains('मिनट'));
    expect(feedbackErrorMessage(status: 400, body: {'error': 'bad_form'}), 'फ़ॉर्म पूरा नहीं भरा जा सका — फिर कोशिश करें');
    expect(feedbackErrorMessage(status: 503, body: {'error': 'migration_pending'}), contains('तैयार नहीं'));
    expect(feedbackErrorMessage(status: 503, body: {'error': 'r2_unavailable'}), contains('फ़ोटो अभी सहेजी नहीं'));
    expect(feedbackErrorMessage(status: 401, body: {'error': 'unauthorized'}), 'भेज नहीं सके (त्रुटि 401) — ड्राफ़्ट सुरक्षित है');
  });

  test('optional name is omitted and 201 is treated as success', () async {
    final adapter = _StatusAdapter(201, '{"ok":true,"id":"t1","has_image":false,"uid_verified":false}');
    final client = FeedbackClient(dio: Dio()..httpClientAdapter = adapter, base: 'https://example.test');
    await client.saveDraft(const FeedbackDraft(message: 'टेस्ट सुझाव', rating: 5));
    final err = await client.submit(name: '', message: 'टेस्ट सुझाव', rating: 5, appVersion: '1.0.0+2');
    expect(err, isNull);
    expect(adapter.lastFields.containsKey('name'), isFalse);
    expect(adapter.lastFields['message'], 'टेस्ट सुझाव');
    expect(adapter.lastFields['rating'], '5');
    expect(adapter.lastFields['app_version'], '1.0.0+2');
    expect(client.loadDraft().isEmpty, isTrue);
  });
}


class _FailAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    throw DioException(requestOptions: options, type: DioExceptionType.connectionError, message: 'down');
  }
}

class _StatusAdapter implements HttpClientAdapter {
  _StatusAdapter(this.status, this.body);
  final int status;
  final String body;
  final Map<String, String> lastFields = {};

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) {
      final chunks = <int>[];
      await for (final c in requestStream) {
        chunks.addAll(c);
      }
      lastFields.addAll(_parseMultipartText(utf8.decode(chunks)));
    }
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }
}

Map<String, String> _parseMultipartText(String raw) {
  final out = <String, String>{};
  final blocks = raw.split(RegExp(r'\r?\n--'));
  for (final block in blocks) {
    final nameMatch = RegExp(r'name="([^"]+)"').firstMatch(block);
    if (nameMatch == null) continue;
    final name = nameMatch.group(1)!;
    if (name == 'image') continue;
    final split = block.split(RegExp(r'\r?\n\r?\n'));
    if (split.length < 2) continue;
    out[name] = split.sublist(1).join('\n').trim();
  }
  return out;
}
