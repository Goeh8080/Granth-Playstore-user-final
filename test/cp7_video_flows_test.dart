import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/widgets/granth_view_setting.dart';
import 'package:granthprabandhan/widgets/remote_media.dart';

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
}
