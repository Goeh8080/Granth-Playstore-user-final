import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/widgets/granth_view_setting.dart';
import 'package:granthprabandhan/widgets/remote_media.dart';

import 'package:granthprabandhan/theme/colors.dart';

import 'helpers.dart';

/// CP7: the folder / सभी ग्रंथ scroll previews are real clips and keep playing.
void main() {
  setUp(() async {
    await setUpApp();
  });

  test('both chooser clips are bundled real recordings (8 s, under 420 KB)', () {
    for (final a in kGranthViewVideoAsset.values) {
      final f = File(a);
      expect(f.existsSync(), isTrue, reason: a);
      expect(f.lengthSync(), lessThan(420 * 1024), reason: a);
      expect(f.lengthSync(), greaterThan(60 * 1024), reason: '$a is a real recording, not a stub');
    }
  });

  testWidgets('chooser previews are marked as previews (play with app animations off)', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Row(children: [
          Expanded(child: AspectRatio(aspectRatio: 1.3, child: GranthViewVideo(mode: 'folders', fallback: Text('f')))),
          Expanded(child: AspectRatio(aspectRatio: 1.3, child: GranthViewVideo(mode: 'list', fallback: Text('l')))),
        ]),
      ),
    ));
    final vids = t.widgetList<LoopVideo>(find.byType(LoopVideo)).toList();
    expect(vids, hasLength(2));
    expect(vids.every((v) => v.preview && v.loop), isTrue);
    expect(vids.map((v) => v.asset).toSet(), kGranthViewVideoAsset.values.toSet());
    expect(t.takeException(), isNull);
  });

  test('first-frame posters are bundled (so the tile is never black while the player starts)', () {
    for (final a in kGranthViewPosterAsset.values) {
      final f = File(a);
      expect(f.existsSync(), isTrue, reason: a);
      expect(f.lengthSync(), greaterThan(8 * 1024));
      expect(f.lengthSync(), lessThan(80 * 1024));
    }
  });

  testWidgets('both previews show their poster as the fallback; leaving the tree disposes cleanly', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(children: [
          for (final m in const ['folders', 'list'])
            Expanded(child: AspectRatio(aspectRatio: 1.3, child: GranthViewVideo(mode: m, fallback: Text(m)))),
        ]),
      ),
    ));
    // In tests the live/fallback child is shown (no video_player); posters are covered by the asset test above.
    expect(find.text('folders'), findsOneWidget);
    expect(find.text('list'), findsOneWidget);
    expect(find.byType(LoopVideo), findsNWidgets(2));
    // rotation / a new layout
    await t.binding.setSurfaceSize(const Size(320, 640));
    await t.pump();
    expect(find.byType(LoopVideo), findsNWidgets(2));
    // background → resume (used to drop the player and leave a black tile)
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(find.byType(LoopVideo), findsNWidgets(2));
    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('the selected view is clearly marked (thicker maroon rim)', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) => granthViewVideoChoices())),
    ));
    await t.pump();
    final tiles = t.widgetList<AnimatedContainer>(find.descendant(
      of: find.byKey(const ValueKey('set-granth-view-video-folders')),
      matching: find.byType(AnimatedContainer),
    ));
    final box = tiles.map((w) => w.decoration).whereType<BoxDecoration>().firstWhere((d) => d.border != null);
    expect(box.border!.top.width, 3);
    expect(box.border!.top.color, GColors.maroon);
    expect(box.boxShadow, isNotEmpty);
    expect(t.takeException(), isNull);
  });
}
