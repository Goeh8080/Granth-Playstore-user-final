import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/services/pdf_builder.dart';

import 'no_blank_pages_test.dart' show pdfPages;
import 'pdf_render_test.dart' show loadFonts;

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

  testWidgets('विषय सूची: long Hindi main text and metadata wrap fully, TOC page count matches', (t) async {
    await t.runAsync(loadFonts);
    final longMain = List.filled(12, 'कबीर साहेब ने कहा कि पूर्ण गुरु की शरण में जाकर ही जीव का कल्याण होता है।').join(' ');
    final longMeta = List.filled(6, 'सद्ग्रंथ ज्ञान गंगा अध्याय भक्ति और मोक्ष मार्ग').join(' · ');
    expect(longMain.length, greaterThan(400));
    expect(longMeta.length, greaterThan(200));

    final oneLine = tocRowExtent(PdfContentsRow('क', '', 'क', 1));
    final mainRow = PdfContentsRow('प्रमाण 1', 'विषय', longMain, 1, 'ग्रंथ');
    final metaRow = PdfContentsRow('क', '', '', 1, longMeta);
    final metaOne = tocRowExtent(PdfContentsRow('क', '', '', 1, 'ग्रंथ'));
    // Wrapped rows are several lines tall; the old ellipsis bug kept them at one line.
    expect(tocRowExtent(mainRow), greaterThan(oneLine * 3));
    expect(tocRowExtent(metaRow), greaterThan(metaOne + 20)); // detail wraps past its single line

    final proto = [for (var i = 0; i < 30; i++) PdfContentsRow('प्रमाण ${i + 1}', 'विषय ${i % 3}', longMain, 1, longMeta)];
    final real = [for (var i = 0; i < 30; i++) PdfContentsRow('प्रमाण ${i + 1}', 'विषय ${i % 3}', longMain, 120 + i, longMeta)];
    final toc = tocPageCount(proto);
    expect(toc, greaterThan(1));
    expect(tocPageCount(real), toc);
    expect(tocPaginate(real).fold<int>(0, (n, c) => n + c.length), 30);

    final b = BookPdfBuilder(contents: true);
    final pdf = await t.runAsync(() => b.build(
      [
        PdfSpec(title: 'वेद', subtitle: 'लेखक', body: 'वेद ग्रंथ', cover: true),
        for (var i = 0; i < 30; i++) PdfSpec(title: 'प्रमाण ${i + 1}', subtitle: 'विषय ${i % 3}', body: longMain, meta: longMeta),
      ],
      PdfStyle.fill90,
    ));
    expect(pdfPages(pdf!), 1 + toc + 30);
    expect(b.contentsRows, hasLength(30));
  });
}
