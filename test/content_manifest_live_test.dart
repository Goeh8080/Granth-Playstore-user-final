// Worker #46 live body, fetched 5 Dec 2026 (read-only). Confirms the app parses the
// production /content/manifest.json: empty sections use bundled fallback, omitted logo
// stays shiny, omitted terms stay bundled, extra fields (label, rev) are ignored.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/legal/legal_pages.dart';
import 'package:granthprabandhan/services/content_manifest.dart';

void main() {
  test('parses the live Worker #46 manifest body', () {
    final raw = File('test/fixtures/content_manifest_live.json').readAsStringSync();
    expect(raw, isNotEmpty);
    final json = jsonDecode(raw);
    expect(json, isA<Map>());
    final p = parseContentManifest(json);
    expect(p, isNotNull);
    expect(p!.schema, 1);
    expect(p.revision, 0);
    // Sections present but empty → flagged, lists stay empty (bundled at the UI layer).
    expect(p.hasBhakti, isTrue);
    expect(p.books, isEmpty);
    expect(p.bhaktiItems, isEmpty);
    expect(p.playerImage, isNull);
    expect(p.hasAarti, isTrue);
    expect(p.aartiItems, isEmpty);
    expect(p.hasCounter, isTrue);
    expect(p.counterItems, isEmpty);
    expect(p.counterTheme, 'system');
    expect(p.hasPdfs, isTrue);
    expect(p.granthPdfs, isEmpty);
    // Logo section omitted until an admin edits it → shiny bundled default.
    expect(p.hasLogo, isFalse);
    expect(p.logoMode, 'shiny');
    expect(p.logoPack, 'default');
    expect(p.logoShiny, isTrue);
    // terms omitted when empty → bundled fallback.
    expect(p.hasTerms, isFalse);
    expect(p.terms, isNull);
  });

  test('ContentManifest.termsDoc falls back to the bundled text when terms are omitted', () {
    final p = parseContentManifest(jsonDecode(File('test/fixtures/content_manifest_live.json').readAsStringSync()))!;
    ContentManifest.I.debugSet(p);
    addTearDown(ContentManifest.I.debugReset);
    final doc = ContentManifest.I.termsDoc();
    expect(doc.title, kBundledTermsTitle);
    expect(doc.body, contains('ग्रंथ प्रबंधन इस्तेमाल करके'));
    final terms = legalBySlug('terms');
    expect(terms, isNotNull);
    expect(terms!.title, kBundledTermsTitle);
    expect(terms.blocks(), isNotEmpty);
  });

  test('sections.terms title/body/updated_at override the bundled page', () {
    final p = parseContentManifest({
      'schema': 1,
      'revision': 3,
      'sections': {
        'terms': {
          'label': 'ignored',
          'rev': 9,
          'settings': {},
          'title': 'नियम (admin)',
          'body': '## नमस्ते\n\nयह admin का पाठ है।',
          'updated_at': '2026-12-05T10:00:00Z',
        },
      },
    });
    expect(p, isNotNull);
    expect(p!.hasTerms, isTrue);
    expect(p.terms?.title, 'नियम (admin)');
    expect(p.terms?.body, contains('admin का पाठ'));
    expect(p.terms?.updatedAt, '2026-12-05T10:00:00Z');
    ContentManifest.I.debugSet(p);
    addTearDown(ContentManifest.I.debugReset);
    expect(ContentManifest.I.termsDoc().title, 'नियम (admin)');
    expect(legalBySlug('terms')!.title, 'नियम (admin)');
  });
}
