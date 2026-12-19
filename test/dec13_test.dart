// Dec 13 batch: one /open share link (Android + web), in-app Original PDFs (archive.org root
// cause), YouTube web embed (error 153), Aarti inside the shell, smart in-chat answers (AI-1/2/5),
// and the sign-in waits for Firebase start-up (first-tap failure).
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/ai/chat_actions.dart';
import 'package:granthprabandhan/ai/chat_store.dart';
import 'package:granthprabandhan/models/models.dart';
import 'package:granthprabandhan/services/api.dart';
import 'package:granthprabandhan/services/firebase_bridge.dart';
import 'package:granthprabandhan/services/original_pdf.dart';
import 'package:granthprabandhan/state/router.dart';
import 'package:granthprabandhan/widgets/trending_card.dart';
import 'package:granthprabandhan/widgets/youtube_player_box.dart';

import 'helpers.dart';

void main() {
  group('deep links: https://granth.wnmsolutions.com/open for Android and web', () {
    test('share link', () {
      expect(kShareBase, 'https://granth.wnmsolutions.com/');
      expect(shareLink('praman', '5'), 'https://granth.wnmsolutions.com/?id=5');
      expect(shareLink('granth', '7'), 'https://granth.wnmsolutions.com/?granth=7');
      expect(webShareBase(Uri.parse('https://granth-management.web.app/x')), 'https://granth-management.web.app/');
    });
    test('new and legacy links open the exact route', () {
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/open?id=5')), '#/pramans?id=5');
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/open?topic=3')), '#/pramans?topic=3');
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/open?granth=9')), '#/pramans?granth=9');
      expect(hashFromLink(Uri.parse('https://granthprabandhan.pages.dev/open?id=1')), '#/pramans?id=1');
      expect(hashFromLink(Uri.parse('https://granth.grok.me/open?topic=2')), '#/pramans?topic=2');
      expect(hashFromLink(Uri.parse('granth://open?id=4')), '#/pramans?id=4');
      expect(hashFromLink(Uri.parse('https://example.com/open?id=5')), isNull);
      expect(hashFromLink(Uri.parse('https://granth.wnmsolutions.com/other?id=5')), isNull);
    });
  });

  group('Original PDF (archive.org pages are not PDFs)', () {
    const details = 'https://archive.org/details/bhagavad-gita-hindi-gitapress-code-17/page/n7/mode/1up';
    test('archive.org details → in-app embed reader', () {
      expect(archiveOrgId(details), 'bhagavad-gita-hindi-gitapress-code-17');
      expect(originalPdfViewUrl(details), 'https://archive.org/embed/bhagavad-gita-hindi-gitapress-code-17');
      expect(isDirectPdfUrl(details), isFalse);
      expect(isDirectPdfUrl('https://www.jagatgururampalji.org/gyan_ganga_hindi.pdf'), isTrue);
      expect(archiveOrgId('https://example.com/details/x'), isNull);
    });
    test('web frame url', () {
      const pdf = 'https://www.jagatgururampalji.org/gyan_ganga_hindi.pdf';
      expect(webPdfFrameUrl(pdf, mobile: false), startsWith('https://docs.google.com/gview?embedded=1&url='));
      expect(webPdfFrameUrl(pdf, mobile: true), startsWith('https://docs.google.com/gview?embedded=1&url='));
      expect(webPdfFrameUrl(details, mobile: true), 'https://archive.org/embed/bhagavad-gita-hindi-gitapress-code-17');
    });
  });

  test('YouTube web embed (error 153): youtube.com/embed + enablejsapi + origin', () {
    final u = youtubeWebEmbedUrl('https://youtu.be/wqlb4C68xOI?si=abc', start: 30, origin: Uri.parse('https://granth.wnmsolutions.com/open'));
    expect(u, startsWith('https://www.youtube.com/embed/wqlb4C68xOI?enablejsapi=1'));
    expect(u, contains('&start=30'));
    expect(u, contains('&origin=https%3A%2F%2Fgranth.wnmsolutions.com'));
  });

  test('Aarti opens inside the shell (default masthead), Back goes to भक्ति बोध', () {
    expect(GRoute.parse('#/bhakti/aarti').legalPage, 'aarti');
    expect(AppNav.ancestorsOf('#/bhakti/aarti'), ['#/dashboard', '#/bhakti']);
  });

  group('smart in-chat answers', () {
    final granths = [
      Granth({'id': '1', 'title': 'श्रीमद्भगवद्गीता', 'granthURL': 'https://archive.org/details/gita-x'}),
      Granth({'id': '2', 'title': 'शिव पुराण', 'granthURL': ''}),
    ];
    final topics = [Topic({'id': '11', 'title': 'सृष्टि रचना'})];
    final pramans = [Praman({'id': '21', 'title': 'कबीर परमेश्वर', 'granth_id': '1', 'topic_id': '11'})];
    LocalReply? ask(String q, [List<ChatAction> last = const []]) => LocalIntents.reply(q, granths: granths, topics: topics, pramans: pramans, lastActions: last);

    test('AI-1/2: "Gita ki pdf de" → Highlight or Original, then "1" / "2" runs it', () {
      final r = ask('Gita ki pdf de')!;
      expect(r.actions.map((a) => a.kind), ['pdf_highlight', 'pdf_original']);
      final one = ask('1', r.actions)!;
      expect(one.actions.single.kind, 'pdf_highlight');
      expect(one.actions.single.auto, isTrue);
      final two = ask('original', r.actions)!;
      expect(two.actions.single.kind, 'pdf_original');
      expect(two.actions.single.url, 'https://archive.org/details/gita-x');
      expect(ask('गीता की पीडीएफ चाहिए')!.actions.first.granthId, '1');
      expect(ask('shiv puran pdf')!.actions.map((a) => a.kind), ['pdf_highlight']);
    });
    test('AI-5: "bhai gita kaha he khol de" → confirm + open route', () {
      final r = ask('bhai gita kaha he khol de')!;
      expect(r.text, contains('श्रीमद्भगवद्गीता'));
      expect(r.actions.single.route, '#/pramans?granth=1');
      expect(ask('aarti kholo')!.actions.single.route, '#/bhakti/aarti');
      expect(ask('सृष्टि रचना कहाँ है')!.actions.single.route, '#/pramans?topic=11');
    });
    test('other questions still go to the AI', () {
      expect(ask('सत भक्ति क्या है'), isNull);
      expect(ask('hello'), isNull);
    });
    test('actions are saved with the chat', () {
      final m = ChatMsg(role: 'assistant', text: 'x', actions: const [ChatAction(kind: 'open', label: 'खोलें', route: '#/bhakti')]);
      final back = ChatMsg.fromJson(m.toJson())!;
      expect(back.actions.single.route, '#/bhakti');
    });
  });

  test('trending: Granths, Topics and Pramaans', () {
    final t = trendingAll(
      [Granth({'id': '1', 'title': 'A', 'pramanCount': '3'}), Granth({'id': '2', 'title': 'B', 'pramanCount': '9'})],
      [Topic({'id': '5', 'title': 'T', 'praman_count': '2'})],
      [Praman({'id': '7', 'title': 'P7'}), Praman({'id': '40', 'title': 'P40'})],
      const [],
    );
    expect(t.granths.map((g) => g.id), ['2', '1']);
    expect(t.topics.single.id, '5');
    expect(t.pramans.first.id, '40');
  });

  group('sign-in waits for Firebase start-up (first tap failed before)', () {
    late FirebaseBridge fb;
    setUp(() async {
      await setUpApp();
      fb = FirebaseBridge.I;
      await fb.debugSetAccount(null);
    });
    tearDown(() async {
      fb.debugGoogleStep = null;
      fb.debugInit = null;
      fb.debugResetInit();
      fb.ready = false;
      await fb.debugSetAccount(null);
    });
    test('init completes before the Google picker starts', () async {
      final calls = <String>[];
      fb.ready = false;
      fb.debugResetInit();
      fb.debugInit = () async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        calls.add('init');
        fb.ready = true;
      };
      fb.debugGoogleStep = (s) async {
        calls.add(s);
        return s == 'authenticate' ? 'id' : const AccountInfo(email: 'a@gmail.com');
      };
      expect(await fb.signIn(), isNull);
      expect(calls, ['init', 'authenticate', 'credential']);
      expect(fb.signedIn, isTrue);
    });
    test('one shared start-up for every caller; a failed one is retried', () async {
      var runs = 0;
      fb.ready = false;
      fb.debugResetInit();
      fb.debugInit = () async {
        runs++;
        if (runs >= 2) fb.ready = true;
      };
      await Future.wait([fb.init(), fb.init()]);
      expect(runs, 1);
      expect(fb.ready, isFalse);
      await fb.init();
      expect(runs, 2);
      expect(fb.ready, isTrue);
    });
    test('the picker is no longer cut off at 10 s', () {
      expect(kSignInTimeout.inSeconds, greaterThanOrEqualTo(60));
    });
  });
}
