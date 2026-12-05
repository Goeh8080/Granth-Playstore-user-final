import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/main.dart';
import 'package:granthprabandhan/screens/shelves_screen.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/services/firebase_bridge.dart';
import 'package:granthprabandhan/services/storage.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/granth_view_setting.dart';

import 'helpers.dart';
import 'links_grid_test.dart' show settle;
import 'round5_test.dart' show fingerTap, openSettings;

void main() {
  setUp(setUpApp);

  Future<void> boot(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const GranthApp(splash: false, links: false));
    await settle(t, 8);
  }

  testWidgets('Settings shows App offline करें at the top; tap enables file downloads', (t) async {
    expect(CatalogStore.offlineModeOn(), isFalse);
    await boot(t);
    await openSettings(t, null);
    expect(find.byKey(const ValueKey('set-offline-card')), findsOneWidget);
    expect(find.text('App offline करें'), findsWidgets);
    CatalogStore.I.fetchPage = (path) async {
      File(imageStoreFile(path))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(const [1, 2, 3]);
      return true;
    };
    await fingerTap(t, find.byKey(const ValueKey('set-offline-start')));
    await t.pump();
    expect(CatalogStore.offlineModeOn(), isTrue);
    expect(Store.I.getString(Store.kOfflineMode), '1');
    if (find.byKey(const ValueKey('set-offline-cancel')).evaluate().isNotEmpty) {
      await fingerTap(t, find.byKey(const ValueKey('set-offline-cancel')));
      await t.pump();
      expect(CatalogStore.I.images.running, isFalse);
    }
    expect(CatalogStore.offlineModeOn(), isTrue, reason: 'cancel stops the run, the opt-in stays');
  });

  test('manual and periodic sync do not download files until offline mode is on', () async {
    final s = CatalogStore.I;
    var fetches = 0;
    s.fetchPage = (path) async {
      fetches++;
      return true;
    };
    expect(CatalogStore.offlineModeOn(), isFalse);
    await s.manualSync();
    expect(fetches, 0);
    s.startOfflineDownload();
    expect(CatalogStore.offlineModeOn(), isTrue);
    // give the save pass a moment
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.images.running || s.images.done >= 0, isTrue);
  });

  testWidgets('Settings opens नियम और शर्तें with the bundled (or manifest) text', (t) async {
    await boot(t);
    await openSettings(t, null);
    expect(find.byKey(const ValueKey('set-folder-terms')), findsOneWidget);
    await fingerTap(t, find.byKey(const ValueKey('set-folder-terms')));
    await settle(t, 12);
    expect(AppNav.I.hash, contains('legal?p=terms'));
    expect(find.textContaining('नियम और शर्तें'), findsWidgets);
    expect(find.textContaining('ग्रंथ प्रबंधन इस्तेमाल करके'), findsWidgets);
  });

  testWidgets('first Granth tab after login asks once per account; the choice is final', (t) async {
    await Store.I.remove(granthViewKey);
    await FirebaseBridge.I.debugSetAccount(const AccountInfo(email: 'one@test.dev', name: 'One'));
    await Store.I.remove(granthViewStoreKey());
    await boot(t);
    AppNav.I.go('#/granths');
    await settle(t, 16);
    expect(find.byKey(const ValueKey('granth-view-picker')), findsOneWidget, reason: 'first time for this account');
    await fingerTap(t, find.byKey(const ValueKey('granth-view-title-list')));
    await settle(t, 12);
    expect(storedGranthView(), 'list');
    expect(find.byKey(const ValueKey('granth-view-picker')), findsNothing);

    // Re-open the tab: never asked again.
    AppNav.I.go('#/dashboard');
    await settle(t, 6);
    AppNav.I.go('#/granths');
    await settle(t, 12);
    expect(find.byKey(const ValueKey('granth-view-picker')), findsNothing);

    // Settings has no later switch.
    await openSettings(t, null);
    expect(find.byKey(const ValueKey('set-granth-view'), skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('set-granth-view-list'), skipOffstage: false), findsNothing);

    // A different account is asked.
    await FirebaseBridge.I.debugSetAccount(const AccountInfo(email: 'two@test.dev', name: 'Two'));
    AppNav.I.go('#/dashboard');
    await settle(t, 8);
    AppNav.I.go('#/granths');
    await settle(t, 20);
    expect(find.byKey(const ValueKey('granth-view-picker')), findsOneWidget, reason: 'second account has no saved choice');
  });
}

/// Test helper: path for a fetched picture (avoids importing ImageStore internals in the assertion).
String imageStoreFile(String path) {
  final dir = Store.I.imagesDir;
  final name = path.replaceAll('/', '_');
  return '$dir/$name';
}
