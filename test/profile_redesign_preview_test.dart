import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/data/india_locations.dart';
import 'package:granthprabandhan/screens/profile_onboarding_screen.dart';
import 'package:granthprabandhan/services/user_profile_service.dart';
import 'package:flutter/rendering.dart';
import 'package:granthprabandhan/theme/colors.dart';

import 'helpers.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? s, Future<void>? c) => handler(o);
  @override
  void close({bool force = false}) {}
}

Future<void> _loadFonts() async {
  for (final e in {
    'NotoDeva': ['NotoSansDevanagari-Regular', 'NotoSansDevanagari-Medium', 'NotoSansDevanagari-SemiBold'],
    'DMSans': ['DMSans-Regular', 'DMSans-Medium', 'DMSans-SemiBold'],
    'NotoDevaFull': ['NotoSansDevanagari-Full'],
    'TiroDevanagari': ['TiroDevanagariSanskrit-Regular'],
    'Roboto': ['DMSans-Regular'],
  }.entries) {
    final l = FontLoader(e.key);
    for (final f in e.value) {
      l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
    }
    await l.load();
  }
  final icons = File('/home/box/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons');
    l.addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
  final emoji = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
  if (emoji.existsSync()) {
    final l = FontLoader('NotoColorEmoji');
    l.addFont(Future.value(ByteData.sublistView(emoji.readAsBytesSync())));
    await l.load();
  }
}

void main() {
  setUpAll(() async {
    await setUpApp();
  });

  test('india_locations has 28 states + 8 UTs with places', () {
    expect(kIndiaStates.length, 36);
    expect(kIndiaStates.where((s) => s.unionTerritory).length, 8);
    for (final s in kIndiaStates) {
      expect(s.places, isNotEmpty, reason: s.en);
      for (final p in s.places) {
        expect(p.en.length, lessThanOrEqualTo(80));
      }
    }
    final mp = findIndiaState('Madhya Pradesh')!;
    expect(mp.places.length, greaterThan(60));
    expect(findIndiaState('मध्य प्रदेश')!.en, 'Madhya Pradesh');
    expect(mp.places.any((p) => p.matches('भोपाल')), isTrue);
    expect(isIndiaCountry('India'), isTrue);
    expect(isIndiaCountry('Nepal'), isFalse);
  });

  testWidgets('redesigned profile: slider, pickers, and all 8 fields posted', (t) async {
    await t.runAsync(_loadFonts);
    await t.binding.setSurfaceSize(const Size(412, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));

    Map<String, dynamic>? body;
    final dio = Dio(BaseOptions(responseType: ResponseType.plain, validateStatus: (s) => s != null && s < 600))
      ..httpClientAdapter = _FakeAdapter((o) async {
        body = jsonDecode(o.data as String) as Map<String, dynamic>;
        return ResponseBody.fromString(jsonEncode({'ok': true, 'exists': true, 'completed': true, 'profile': body}), 200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
      });
    final svc = UserProfileService(dio: dio, base: 'https://example.workers.dev', enabled: true, tokenLoader: () async => 'tok');

    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: UserProfileScreen(mandatory: true, service: svc),
    ));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-age')), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('profile-age-plus')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('profile-age-plus')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('profile-age-minus')));
    await t.pump();
    expect(find.text('26'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('profile-name')), 'Goutam');
    await t.enterText(find.byKey(const ValueKey('profile-surname')), 'Choubey');
    await t.enterText(find.byKey(const ValueKey('profile-mobile')), '9876543210');

    // Country defaults to India; state picker is a searchable sheet.
    expect(find.textContaining('India'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('profile-state')));
    await t.tap(find.byKey(const ValueKey('profile-state')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'मध्य');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('picker-item-Madhya Pradesh')));
    await t.pumpAndSettle();

    await t.ensureVisible(find.byKey(const ValueKey('profile-city')));
    await t.tap(find.byKey(const ValueKey('profile-city')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'Bhopal');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('picker-item-Bhopal')));
    await t.pumpAndSettle();

    await t.ensureVisible(find.byKey(const ValueKey('profile-save')));
    await t.tap(find.byKey(const ValueKey('profile-save')));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));

    expect(body, isNotNull);
    expect(body!['name'], 'Goutam');
    expect(body!['surname'], 'Choubey');
    expect(body!['mobile'], '9876543210');
    expect(body!['age'], 26);
    expect(body!['country'], 'India');
    expect(body!['state'], 'Madhya Pradesh');
    expect(body!['district'], 'Bhopal');
    expect(body!['city'], 'Bhopal');
    expect(body!['id_token'], 'tok');
  });

  testWidgets('settings edit opens redesigned form pre-filled', (t) async {
    await t.runAsync(_loadFonts);
    await t.binding.setSurfaceSize(const Size(412, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final svc = UserProfileService(enabled: false);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: UserProfileScreen(
        mandatory: false,
        service: svc,
        initial: const UserProfile(
          name: 'Goutam', surname: 'Choubey', mobile: '9876543210', age: 32,
          country: 'India', state: 'Madhya Pradesh', district: 'Bhopal', city: 'Bhopal',
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('प्रोफ़ाइल संपादित करें'), findsOneWidget);
    expect(find.text('32'), findsOneWidget);
    expect(find.textContaining('Madhya Pradesh'), findsOneWidget);
    expect(find.textContaining('Bhopal'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-logout')), findsNothing);
  });

  testWidgets('preview screenshot', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(824, 2180);
    t.view.devicePixelRatio = 2.0;
    addTearDown(() => t.view.reset());
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: UserProfileScreen(
          mandatory: true,
          service: UserProfileService(enabled: false),
          initial: const UserProfile(
            name: 'Goutam', surname: 'Choubey', mobile: '9876543210', age: 28,
            country: 'India', state: 'Madhya Pradesh', district: 'Bhopal', city: 'Bhopal',
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2.0);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      Directory('/workspace/profile-preview').createSync(recursive: true);
      File('/workspace/profile-preview/profile_onboarding_preview.png').writeAsBytesSync(d!.buffer.asUint8List());
    });

    // State picker sheet preview
    await t.tap(find.byKey(const ValueKey('profile-state')));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2.0);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      File('/workspace/profile-preview/state_picker_preview.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  });
}
