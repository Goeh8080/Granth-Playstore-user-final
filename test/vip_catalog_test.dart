import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/ai/ai_client.dart';
import 'package:granthprabandhan/ai/chat_store.dart';
import 'package:granthprabandhan/ai/extra_sources.dart';
import 'package:granthprabandhan/ai/retriever.dart';
import 'package:granthprabandhan/services/api.dart';
import 'package:granthprabandhan/services/catalog_store.dart';
import 'package:granthprabandhan/services/search.dart';
import 'package:granthprabandhan/services/vip_catalog.dart';
import 'package:granthprabandhan/state/router.dart';

import 'helpers.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final String body;
  final List<RequestOptions> seen = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? req, Future<void>? cancel) async {
    seen.add(o);
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _vipBody = {
  'authenticated': true,
  'granths': [
    {
      'id': 'vip_g_1',
      'vip': true,
      'visibility': 'vip',
      'name': 'गुप्त बोध सागर',
      'author': 'कबीर साहेब',
      'topic': 'गीता ज्ञान',
      'description': 'सीमित ग्रंथ',
      'cover_url': 'https://granth-admin.vedpuran8090.workers.dev/vip/media/cover1.jpg',
    },
    {
      'id': 'vip_g_2',
      'name': 'नया विषय ग्रंथ',
      'author': 'लेखक',
      'topic': 'वीआईपी विषय',
      'cover_url': '/vip/media/cover2.png',
    },
  ],
  'pramans': [
    {
      'id': 'vip_p_1',
      'granth_id': 'vip_g_1',
      'granth_name': 'गुप्त बोध सागर',
      'vip': true,
      'title': 'गुप्त प्रमाण पृष्ठ',
      'page_no': '42',
      'description': 'अनोखा वीआईपी शब्द',
      'image_url': 'https://granth-admin.vedpuran8090.workers.dev/vip/media/p1.jpg',
    },
  ],
};

VipCatalogService _service(_Adapter adapter, {required bool Function() signedIn}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return VipCatalogService(
    dio: dio,
    base: 'https://granth-admin.vedpuran8090.workers.dev',
    tokenLoader: () async => 'token',
    signedIn: signedIn,
    uid: () => 'u1',
    enabled: true,
  );
}

void main() {
  setUp(() async {
    await setUpApp();
    VipCatalogService.I = VipCatalogService(enabled: false);
    VipCitationStore.I.clear();
  });

  test('parses VIP granths and pramans with string ids', () {
    final vip = parseVipCatalog(_vipBody);
    expect(vip.authenticated, isTrue);
    expect(vip.granths.map((g) => g.id), ['vip_g_1', 'vip_g_2']);
    expect(vip.granths.first.title, 'गुप्त बोध सागर');
    expect(vip.granths.first.imagePath, 'vip/media/cover1.jpg');
    expect(vip.pramans.single.id, 'vip_p_1');
    expect(vip.pramans.single.granthId, 'vip_g_1');
    expect(vip.pramans.single.imagePath, 'vip/media/p1.jpg');
    expect(vip.pramans.single.raw['page_no'], '42');
    expect(isVipPramanId('vip_p_1'), isTrue);
    expect(isVipId('100'), isFalse);
  });

  test('merges VIP rows into the catalog and search beside numeric PHP ids', () {
    final base = sampleCatalog();
    final merged = mergeVipCatalog(base, parseVipCatalog(_vipBody));
    expect(merged.granths.map((g) => g.id), containsAll(['10', '11', 'vip_g_1', 'vip_g_2']));
    expect(merged.pramans.map((p) => p.id), containsAll(['100', '101', '102', 'vip_p_1']));
    final p = merged.pramans.firstWhere((e) => e.id == 'vip_p_1');
    expect(p.granthTitle, 'गुप्त बोध सागर');
    expect(p.topicTitle, 'गीता ज्ञान');
    expect(merged.topics.any((t) => t.id == 'vip_t_1' && t.title == 'वीआईपी विषय'), isTrue);

    final hits = searchRows(merged.pramans, 'अनोखा वीआईपी', (e) => CatalogStore.I.pramanDoc(e));
    expect(hits.map((e) => e.id), contains('vip_p_1'));
    final php = searchRows(merged.pramans, 'परम पद', (e) => CatalogStore.I.pramanDoc(e));
    expect(php.map((e) => e.id), contains('100'));

    // A saved PHP catalog never keeps VIP rows.
    final stripped = stripVip(merged);
    expect(stripped.granths.any((g) => isVipId(g.id)), isFalse);
    expect(stripped.pramans.any((e) => isVipId(e.id)), isFalse);
    expect(stripped.topics.any((t) => isVipId(t.id)), isFalse);
  });

  test('catalog store shows VIP rows and drops them on sign-out', () {
    final store = CatalogStore.I..debugSetCatalog(sampleCatalog());
    VipCatalogService.I.debugSet(parseVipCatalog(_vipBody));
    store.debugSetCatalog(sampleCatalog());
    expect(store.pramans.any((p) => p.id == 'vip_p_1'), isTrue);
    expect(store.granths.any((g) => g.id == 'vip_g_1'), isTrue);
    VipCatalogService.I.clear();
    store.debugSetCatalog(sampleCatalog());
    expect(store.pramans.any((p) => isVipId(p.id)), isFalse);
    expect(store.granths.any((g) => isVipId(g.id)), isFalse);
    expect(store.pramans.any((p) => p.id == '100'), isTrue);
  });

  test('401 and 403 clear VIP items; signed-out refresh clears them', () async {
    for (final status in [401, 403]) {
      final svc = _service(_Adapter(status, '{}'), signedIn: () => true);
      svc.debugSet(parseVipCatalog(_vipBody));
      expect(svc.vip.isEmpty, isFalse);
      await svc.refresh();
      expect(svc.vip.isEmpty, isTrue, reason: 'status $status');
    }
    var signedIn = true;
    final ok = _service(_Adapter(200, jsonEncode(_vipBody)), signedIn: () => signedIn);
    await ok.refresh();
    expect(ok.vip.pramans.single.id, 'vip_p_1');
    signedIn = false;
    await ok.refresh();
    expect(ok.vip.isEmpty, isTrue);
    ok.debugSet(parseVipCatalog(_vipBody));
    ok.clear();
    expect(ok.vip.isEmpty, isTrue);
  });

  test('VIP media loads from /vip/media directly, never through /web-proxy', () {
    expect(mediaPath('https://granth-admin.vedpuran8090.workers.dev/vip/media/p1.jpg'), 'vip/media/p1.jpg');
    expect(mediaPath('vip/media/cover1.jpg'), 'vip/media/cover1.jpg');
    expect(mediaPath('vip/media/../secret'), isNull);
    final url = mediaUrl('vip/media/p1.jpg');
    expect(url, 'https://granth-admin.vedpuran8090.workers.dev/vip/media/p1.jpg');
    expect(url.contains('/web-proxy'), isFalse);
    expect(mediaUrl('uploads/a.jpg').endsWith('/uploads/a.jpg'), isTrue);
  });

  test('Tatv AI parses VIP citations and a non-VIP user can still resolve the picture', () {
    final body = jsonEncode({
      'answer': 'यह प्रमाण देखें',
      'cited': [
        100,
        {'id': 'vip_p_9', 'title': 'उद्धृत प्रमाण', 'granth_name': 'गुप्त बोध सागर', 'page_no': '7', 'description': 'उद्धरण', 'image_url': 'https://granth-admin.vedpuran8090.workers.dev/vip/media/cited.jpg'},
      ],
      'refs': ['vip_p_9'],
    });
    final answer = parseAskResponse(200, body);
    expect(answer.cited, [100]);
    expect(answer.vipCitations.single.id, 'vip_p_9');
    expect(answer.vipCitations.single.imageUrl, contains('/vip/media/cited.jpg'));

    final citation = answer.vipCitations.single;
    final resolved = resolveVipCitation('vip_p_9', catalog: sampleCatalog().pramans, citation: citation);
    expect(resolved, isNotNull);
    expect(resolved!.id, 'vip_p_9');
    expect(resolved.imagePath, 'vip/media/cited.jpg');
    expect(resolved.title, 'उद्धृत प्रमाण');
    expect(resolved.granthTitle, 'गुप्त बोध सागर');
    expect(resolved.raw['page_no'], '7');
    expect(resolved.description, contains('उद्धरण'));
    expect(mediaUrl(resolved.imagePath), 'https://granth-admin.vedpuran8090.workers.dev/vip/media/cited.jpg');

    // Saved chats keep the citation, and reloading remembers it for #/pramans?id=vip_p_9.
    final msg = ChatMsg(role: 'assistant', text: answer.answer, cited: answer.cited, vipCitations: answer.vipCitations);
    final saved = ChatMsg.fromJson(jsonDecode(jsonEncode(msg.toJson())))!;
    expect(saved.vipCitations.single.id, 'vip_p_9');
    expect(saved.vipCitations.single.title, 'उद्धृत प्रमाण');
    expect(saved.cited, [100]);
    VipCitationStore.I.clear();
    ChatMsg.fromJson(msg.toJson());
    final again = resolveVipCitation('vip_p_9', catalog: sampleCatalog().pramans);
    expect(again?.imagePath, 'vip/media/cited.jpg');

    // When the user can browse it, the catalog copy wins.
    final browsable = resolveVipCitation('vip_p_1', catalog: mergeVipCatalog(sampleCatalog(), parseVipCatalog(_vipBody)).pramans, citation: const VipCitation(id: 'vip_p_1', title: 'cited copy'));
    expect(browsable!.title, 'गुप्त प्रमाण पृष्ठ');
  });

  test('open links accept ?id= and the preview button ?praman=', () {
    expect(GRoute.parse('#/pramans?id=vip_p_9').pramanId, 'vip_p_9');
    expect(GRoute.parse('#/pramans?praman=vip_p_9').pramanId, 'vip_p_9');
  });

  test('Candidate.id stays an int for PHP pramans and a string for VIP pramans', () {
    final php = candidateOf(sampleCatalog().pramans.first);
    expect(php.id, 100);
    expect(php.toJson()['id'], 100);
    final vip = candidateOf(parseVipCatalog(_vipBody).pramans.single);
    expect(vip.id, 'vip_p_1');
    expect(jsonDecode(jsonEncode(vip.toJson()))['id'], 'vip_p_1');
    expect(isNoteId(vip.id), isFalse);
    expect(isTopicId(vip.id), isFalse);
    expect(isNoteId(kNoteIdBase + 1), isTrue);
  });
}
