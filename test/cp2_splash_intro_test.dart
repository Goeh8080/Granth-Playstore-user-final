import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/screens/splash_screen.dart';
import 'package:granthprabandhan/widgets/common.dart';

/// The pre-video LogoIcon / bead animation (the intro clip is no longer played).
void main() {
  Widget app() => const MaterialApp(
        home: AnimatedSplash(
          duration: Duration(milliseconds: 1900),
          maxWait: Duration(milliseconds: 4000),
          hardLimit: Duration(milliseconds: 6500),
          child: Text('home'),
        ),
      );

  testWidgets('shows the LogoIcon animation and the title, then hands over to the app', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(AnimatedSplash.overlayKey), findsOneWidget);
    expect(find.byType(LogoIcon), findsOneWidget);
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('ग्रंथ प्रबंधन'), findsOneWidget);
    // intro 1.9 s + zoom-out 0.52 s
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(AnimatedSplash.overlayKey), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
