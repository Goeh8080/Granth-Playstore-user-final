import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/pdf_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PdfBuilder header top clearance avoids page-number badge overlap', () {
    // Badge is stamped at y = page.h - 24 with height 18 (6..24pt from top).
    expect(BookPdfBuilder.kHeaderTopClearance, greaterThanOrEqualTo(28.0));
  });

  test('ByteData offset/length view reads exact slice instead of offset 0', () {
    final backing = Uint8List.fromList([0xAA, 0xBB, 0xCC, 0xDD, 0x11, 0x22, 0x33, 0x44]);
    final subview = ByteData.sublistView(backing, 4, 8);
    final sliced = subview.buffer.asUint8List(subview.offsetInBytes, subview.lengthInBytes);
    expect(sliced, equals([0x11, 0x22, 0x33, 0x44]));
  });

  test('PdfBuilder builds cleanly with whitespace-only and Devanagari headers', () async {
    final builder = BookPdfBuilder();
    final bytes = await builder.build(
      [
        PdfSpec(title: '   ', subtitle: '   ', body: '   '),
        PdfSpec(title: 'गीता अध्याय 15', subtitle: 'श्लोक 1-4', body: 'प्रमाण शीर्षक'),
      ],
      PdfStyle.fill90,
    );
    expect(bytes.length, greaterThan(100));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(builder.stampedPages, containsAll([1, 2]));
  });
}
