import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/services/search.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/common.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// Checkpoint 5 (Goutam, refs in /home/box/work/refs/search): tapping a search bar shows the
/// full scrollable list with descriptions; typing (Hinglish too) narrows it; a tap opens the row.
void main() {
  group('Hinglish phonetic keys', () {
    String k(String w) => phoneticKey(foldLatin(transliterate(w)));
    for (final p in [
      ['गीता', 'geeta'],
      ['कबीर', 'kabeer'],
      ['सतलोक', 'satlok'],
      ['ज्ञान', 'gyan'],
      ['ब्रह्मा', 'bramha'],
      ['मोक्ष', 'moksha'],
      ['विष्णु', 'wishnu'],
      ['भक्ति', 'bhakti'],
    ]) {
      test('${p[1]} = ${p[0]}', () => expect(k(p[1]), k(p[0])));
    }
    test('typed Hinglish finds Devanagari rows', () {
      final rows = ['श्रीमद्भगवद्गीता', 'कबीर सागर', 'सतलोक आश्रम', 'गुरु ग्रंथ साहिब'];
      List<String> s(String q) => searchRows(rows, q, makeDoc);
      expect(s('bhagwad geeta').first, 'श्रीमद्भगवद्गीता');
      expect(s('kabeer').first, 'कबीर सागर');
      expect(s('satlok').first, 'सतलोक आश्रम');
      expect(s('granth sahib').first, 'गुरु ग्रंथ साहिब');
    });
  });

  group('tap-open list', () {
    setUp(() async {
      await setUpApp();
    });

    Future<void> boot(WidgetTester t, String hash) async {
      await t.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const GranthApp(splash: false, links: false));
      await settle(t);
      AppNav.I.go(hash);
      await settle(t);
    }

    Finder list() => find.byKey(const ValueKey('search-suggest'));

    testWidgets('topics: tap shows every topic with its description; typing filters; tap opens', (t) async {
      await boot(t, '#/topics');
      expect(list(), findsNothing);
      await t.tap(find.byType(TextField).first);
      await settle(t);
      expect(list(), findsOneWidget);
      expect(find.descendant(of: list(), matching: find.byType(Scrollable)), findsWidgets);
      final topics = CatalogStore.I.topics;
      expect(topics, isNotEmpty);
      final first = topics.reduce((a, b) => (int.tryParse(a.position) ?? 0) <= (int.tryParse(b.position) ?? 0) ? a : b);
      expect(find.byKey(ValueKey('search-suggest-topic-${first.id}')), findsOneWidget);
      if (first.description.trim().isNotEmpty && first.description != first.title) {
        expect(find.descendant(of: list(), matching: find.textContaining(first.description.trim().split('\n').first.substring(0, 4))), findsWidgets);
      }
      await t.enterText(find.byType(TextField).first, 'zzqqxx-none');
      await settle(t);
      expect(find.descendant(of: list(), matching: find.text('कुछ नहीं मिला')), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '');
      await settle(t);
      await t.tap(find.byKey(ValueKey('search-suggest-topic-${first.id}')));
      await settle(t);
      expect(list(), findsNothing);
      expect(AppNav.I.route.topicId, first.id);
      expect(t.takeException(), isNull);
    });

    testWidgets('granths and pramans have the list too', (t) async {
      await boot(t, '#/granths?all=1');
      await t.tap(find.byType(TextField).first);
      await settle(t);
      expect(list(), findsOneWidget);
      final g = CatalogStore.I.granths.first;
      await t.enterText(find.byType(TextField).first, g.title);
      await settle(t);
      expect(find.byKey(ValueKey('search-suggest-granth-${g.id}')), findsOneWidget);
      await t.tap(find.byKey(ValueKey('search-suggest-granth-${g.id}')));
      await settle(t);
      expect(AppNav.I.route.granthId, g.id);

      AppNav.I.go('#/pramans');
      await settle(t);
      await t.tap(find.byType(TextField).first);
      await settle(t);
      expect(list(), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('typing alone (no tap) keeps the old inline filter, no list', (t) async {
      await boot(t, '#/topics');
      await t.enterText(find.byType(SearchField), 'mans');
      await settle(t);
      expect(list(), findsNothing);
    });
  });
}
