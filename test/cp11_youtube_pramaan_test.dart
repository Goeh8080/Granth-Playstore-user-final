import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/models/models.dart';
import 'package:granthprabandhan/screens/youtube_pramaan.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/state/router.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// CP11: YouTube प्रमाण — menu-only list of catalog pramans with a YouTube URL;
/// a tap plays inside the app; Share = video + the app's deep link.
void main() {
  setUp(() async {
    await setUpApp();
  });

  final withVid = Praman({'id': 'p1', 'title': 'गीता अध्याय 15', 'youtube_url': 'https://youtu.be/dQw4w9WgXcQ', 'youtube_start': '42', 'granth_title': 'गीता'});
  final noVid = Praman({'id': 'p2', 'title': 'बिना वीडियो'});

  test('only pramans with a YouTube link; watch URL keeps the start; share has the deep link', () {
    expect(youtubePramans([withVid, noVid]).map((p) => p.id), ['p1']);
    expect(youtubeWatchUrl(withVid), 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s');
    final s = youtubeShareText(withVid);
    expect(s, contains('youtube.com/watch?v=dQw4w9WgXcQ'));
    expect(s, contains('id=p1'), reason: 'deep link back into the app');
  });

  testWidgets('☰ menu → YouTube प्रमाण shows the video cards', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
    CatalogStore.I.debugSetCatalog(Catalog(topics: [], granths: [], pramans: [withVid, noVid]));
    AppNav.I.toggleMenu();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('nav-youtube')));
    await settle(t);
    expect(find.byType(YoutubePramaanPage), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-p2')), findsNothing);
    expect(find.byKey(const ValueKey('yt-share-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-play-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-granth-p1')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('yt-play-p1')));
    await settle(t);
    expect(find.byKey(const ValueKey('yt-player-p1')), findsOneWidget);
    t.takeException(); // network thumbnail is not loaded in tests
  });
}
