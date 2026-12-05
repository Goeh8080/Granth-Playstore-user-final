import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/models/models.dart';
import 'package:granthprabandhan/screens/youtube_pramaan.dart';
import 'package:granthprabandhan/services/api.dart';

/// Link parsing + completeness against the live site list (frozen fixture).
void main() {
  group('youtubeId', () {
    test('bare id, share leftovers, whitespace', () {
      expect(youtubeId('HLhZeRregP0'), 'HLhZeRregP0');
      expect(youtubeId('  HLhZeRregP0  '), 'HLhZeRregP0');
      expect(youtubeId('B410lqQ8UIM?si=vsDhBjRQBiF9wZPM'), 'B410lqQ8UIM');
      expect(youtubeId('0ldq3Wk-nuU?si=jQXT6ubNPjoRMpgw'), '0ldq3Wk-nuU');
      expect(youtubeId('dQw4w9WgXcQ&t=42s'), 'dQw4w9WgXcQ');
      expect(youtubeId('dQw4w9WgXcQ/'), 'dQw4w9WgXcQ');
    });

    test('watch, youtu.be, shorts, live, embed, /v/, nocookie, mobile, no scheme', () {
      expect(youtubeId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://youtu.be/dQw4w9WgXcQ?t=42'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/watch?feature=share&v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://m.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/shorts/dQw4w9WgXcQ?si=abc'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/live/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/embed/dQw4w9WgXcQ?start=10'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/v/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('https://www.youtube.com/e/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('www.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeId('youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    });

    test('empty and unusable values', () {
      expect(youtubeId(null), isNull);
      expect(youtubeId(''), isNull);
      expect(youtubeId('   '), isNull);
      // 16-char paste errors currently on the site — not a valid YouTube id.
      expect(youtubeId('4HeZUZLCgM6IJCef'), isNull);
      expect(youtubeId('tQqJLDL9eUtcaJMa '), isNull);
    });
  });

  group('youtubeStartSeconds', () {
    test('catalog field wins; else t= / start= / clock / 1m30s', () {
      expect(youtubeStartSeconds('https://youtu.be/dQw4w9WgXcQ?t=42'), 42);
      expect(youtubeStartSeconds('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s'), 42);
      expect(youtubeStartSeconds('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1m30s'), 90);
      expect(youtubeStartSeconds('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1:02'), 62);
      expect(youtubeStartSeconds('https://www.youtube.com/watch?v=dQw4w9WgXcQ&start=10'), 10);
      expect(youtubeStartSeconds('https://youtu.be/dQw4w9WgXcQ#t=15'), 15);
      expect(youtubeStartSeconds('https://youtu.be/dQw4w9WgXcQ?t=5', 94), 94, reason: 'declared youtube_start wins');
      expect(youtubeStartSeconds('HLhZeRregP0', 0), 0);
    });
  });

  test('every YouTube praman on the site appears, same titles and order, with granth and topic', () {
    final body = jsonDecode(File('test/fixtures/youtube_pramans_live.json').readAsStringSync()) as Map<String, dynamic>;
    final site = (body['data'] as List).cast<Map<String, dynamic>>();
    expect(site, hasLength(13), reason: 'live list captured 5 Dec 2026 from is_youtube=1');
    final catalog = [
      // A non-YouTube praman must not leak into the list.
      Praman({'id': 'x', 'title': 'बिना वीडियो'}),
      for (final r in site) Praman(r),
    ];
    final shown = youtubePramans(catalog);
    expect(shown.map((p) => p.id).toList(), [for (final r in site) r['id']?.toString()]);
    for (var i = 0; i < site.length; i++) {
      final p = shown[i];
      final r = site[i];
      expect(p.title, r['title'], reason: 'title[$i]');
      expect(p.granthTitle, r['granth_title'], reason: 'granth[$i]');
      expect(p.topicTitle, r['topic_title'], reason: 'topic[$i]');
      expect(p.granthId, isNotEmpty);
      expect(p.topicId, isNotEmpty);
    }
    // 11 of 13 have a parseable id (the other two are malformed on the server).
    expect(shown.where((p) => youtubeId(p.youtubeUrl) != null).length, 11);
    expect(youtubeId(shown[0].youtubeUrl), 'HLhZeRregP0');
    expect(youtubeStartOf(shown.firstWhere((p) => p.id == '392')), 94);
  });
}
