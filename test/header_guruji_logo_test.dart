import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/widgets/common.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// Goutam: the header's left gold icon is Guruji's face (circular crop), not the mala.
void main() {
  setUp(() async {
    await setUpApp();
  });

  test('the face asset is bundled', () {
    expect(File(kGurujiFace).existsSync(), isTrue);
  });

  testWidgets('top header shows Guruji, round, in place of the mala logo', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
    final logo = find.byKey(const ValueKey('header-guruji-logo'));
    expect(logo, findsOneWidget);
    expect(find.descendant(of: logo, matching: find.byType(ClipOval)), findsOneWidget);
    expect(find.byType(LogoIcon), findsNothing);
    final r = t.getRect(logo);
    expect(r.width, r.height);
    expect(r.top, lessThan(120), reason: 'in the maroon top header');
    expect(t.takeException(), isNull);
  });
}
