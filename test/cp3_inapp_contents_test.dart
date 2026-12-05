import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/state/router.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// CP3 follow-up: in-app lists (Topics, a granth's / topic's प्रमाण) lead with the full
/// description, the title / details below — like the PDF विषय सूची.
void main() {
  setUp(() async {
    await setUpApp();
  });

  Future<void> boot(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
  }

  testWidgets('topic cards: description above the numbered title', (t) async {
    await boot(t);
    AppNav.I.go('#/topics');
    await settle(t);
    final topic = CatalogStore.I.topics.firstWhere((x) => x.description.trim().isNotEmpty && x.description.trim() != x.title.trim());
    final desc = find.byKey(ValueKey('topic-desc-${topic.id}'));
    await t.scrollUntilVisible(desc, 300, scrollable: find.byType(Scrollable).first);
    final title = find.text('${topic.position}. ${topic.title}');
    expect(t.getRect(desc).top, lessThan(t.getRect(title).top));
    expect(t.takeException(), isNull);
  });

  testWidgets('praman cards in a granth / topic list: description above the title', (t) async {
    await boot(t);
    final p = CatalogStore.I.pramans.firstWhere((x) => x.description.trim().isNotEmpty && x.description.trim() != x.title.trim());
    for (final h in ['#/pramans?granth=${p.granthId}', '#/pramans?topic=${p.topicId}']) {
      AppNav.I.go(h);
      await settle(t);
      final desc = find.byKey(ValueKey('praman-desc-${p.id}'));
      await t.scrollUntilVisible(desc, 300, scrollable: find.byType(Scrollable).first);
      expect(t.getRect(desc).top, lessThan(t.getRect(find.byKey(ValueKey('praman-title-${p.id}'))).top), reason: h);
      expect(t.takeException(), isNull, reason: h);
    }
  });
}
