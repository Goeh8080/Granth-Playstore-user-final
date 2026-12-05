import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/widgets/common.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;

/// Goutam: the header's left gold icon is the old mala logo (LogoIcon), with a looping shine.
/// Guruji's photo stays on the sign-in mandala, not in the header.
void main() {
  setUp(() async {
    await setUpApp();
  });

  test('the face asset is still bundled for the sign-in mandala', () {
    expect(File(kGurujiFace).existsSync(), isTrue);
  });

  testWidgets('top header shows the mala logo with a shine, not Guruji\'s photo', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t);
    final logo = find.byKey(const ValueKey('header-mala-logo'));
    expect(logo, findsOneWidget);
    expect(find.descendant(of: logo, matching: find.byType(LogoIcon)), findsOneWidget);
    expect(find.descendant(of: logo, matching: find.byType(MalaLogo)), findsOneWidget);
    expect(find.ancestor(of: logo, matching: find.byType(MalaShine)), findsOneWidget);
    expect(find.byType(GurujiLogo), findsNothing);
    expect(find.byKey(const ValueKey('header-guruji-logo')), findsNothing);
    final r = t.getRect(logo);
    expect(r.width, r.height);
    expect(r.top, lessThan(120), reason: 'in the maroon top header');
    await t.pump(const Duration(milliseconds: 800));
    expect(find.ancestor(of: logo, matching: find.byType(MalaShine)), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
