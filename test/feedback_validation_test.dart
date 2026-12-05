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
}

class _FailAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    throw DioException(requestOptions: options, type: DioExceptionType.connectionError, message: 'down');
  }
}
