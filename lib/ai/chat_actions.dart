/// Dec 13 (Goutam, AI-1 / AI-2 / AI-5): smart in-chat answers that the app gives itself, without
/// the AI server — "गीता की PDF दो" (Highlight or Original?), "भाई गीता कहाँ है खोल दे" (open it?).
/// Each answer carries [ChatAction] buttons shown inside the chat bubble.
///
/// AI-3 / AI-4 hook: questions the AI cannot answer already go through [AdminOffer] →
/// ChatController.askAdmin(); the Worker endpoint for unanswered questions plugs in there.
library;

import '../models/models.dart';

class ChatAction {
  const ChatAction({required this.kind, required this.label, this.route, this.granthId = '', this.url = '', this.title = '', this.auto = false});

  /// open | pdf_highlight | pdf_original
  final String kind;
  final String label;
  final String? route;
  final String granthId;
  final String url;
  final String title;

  /// Run once at once (the user already chose it by typing "1" / "highlight"). Not saved.
  final bool auto;

  static const kinds = {'open', 'pdf_highlight', 'pdf_original'};

  Map<String, Object> toJson() => {'kind': kind, 'label': label, 'route': ?route, if (granthId.isNotEmpty) 'granth_id': granthId, if (url.isNotEmpty) 'url': url, if (title.isNotEmpty) 'title': title};

  static ChatAction? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = j['kind'], l = j['label'];
    if (k is! String || !kinds.contains(k) || l is! String || l.isEmpty) return null;
    final r = j['route'];
    final u = j['url'] is String ? j['url'] as String : '';
    return ChatAction(
      kind: k,
      label: l.length > 80 ? l.substring(0, 80) : l,
      route: r is String && r.startsWith('#/') ? r : null,
      granthId: j['granth_id'] is String ? j['granth_id'] as String : '',
      url: u.startsWith('https://') || u.startsWith('http://') ? u : '',
      title: j['title'] is String ? j['title'] as String : '',
    );
  }
}

List<ChatAction> parseChatActions(Object? v) => [
  if (v is List)
    for (final e in v.take(6)) ?ChatAction.fromJson(e),
];

class LocalReply {
  const LocalReply(this.text, this.actions);
  final String text;
  final List<ChatAction> actions;
}

/// Built-in places of the app the AI can open.
const kAppSections = <(String, List<String>, String)>[
  ('भक्ति बोध', ['bhakti bodh', 'bhaktibodh', 'भक्ति बोध', 'भक्तिबोध'], '#/bhakti'),
  ('गुरुजी की पुस्तकें', ['guruji ki kitab', 'guruji ki pustak', 'guruji book', 'गुरुजी की पुस्तक', 'गुरुजी की किताब', 'kitabe', 'पुस्तकें'], '#/bhakti/books'),
  ('आरती', ['aarti', 'arti', 'आरती', 'manglacharan', 'मंगलाचरण'], '#/bhakti/aarti'),
  ('ग्रंथों की Original PDF', ['original pdf', 'ओरिजिनल pdf', 'ओरिजिनल पीडीएफ', 'granth pdf'], '#/granth-pdfs'),
  ('गैलरी', ['gallery', 'गैलरी'], '#/gallery'),
  ('सेटिंग', ['setting', 'सेटिंग'], '#/settings'),
  ('अकाउंट', ['account', 'अकाउंट', 'profile', 'प्रोफ़ाइल'], '#/account'),
  ('आज का प्रमाण', ['aaj ka praman', 'आज का प्रमाण'], '#/today'),
];

/// Hinglish / English words → Devanagari spelling used in the catalog.
const _translit = <String, String>{
  'gita': 'गीता', 'geeta': 'गीता', 'geetha': 'गीता', 'gitaji': 'गीता', 'gitaa': 'गीता',
  'bhagavad': 'भगवद', 'bhagwad': 'भगवद', 'bhagvad': 'भगवद', 'bhagavat': 'भागवत', 'bhagwat': 'भागवत', 'bhagvat': 'भागवत', 'bhagwatam': 'भागवत',
  'ved': 'वेद', 'veda': 'वेद', 'vedas': 'वेद', 'rigved': 'ऋग्वेद', 'rigveda': 'ऋग्वेद', 'yajurved': 'यजुर्वेद', 'yajurveda': 'यजुर्वेद',
  'samved': 'सामवेद', 'samveda': 'सामवेद', 'atharvaved': 'अथर्ववेद', 'atharvaveda': 'अथर्ववेद', 'sukshmved': 'सूक्ष्मवेद',
  'puran': 'पुराण', 'purana': 'पुराण', 'puraan': 'पुराण', 'shiv': 'शिव', 'shiva': 'शिव', 'vishnu': 'विष्णु', 'brahma': 'ब्रह्म',
  'devi': 'देवी', 'garud': 'गरुड', 'garuda': 'गरुड', 'skand': 'स्कन्द', 'markandey': 'मार्कण्डेय', 'padma': 'पद्म', 'agni': 'अग्नि',
  'matsya': 'मत्स्य', 'kurma': 'कूर्म', 'ling': 'लिंग', 'narad': 'नारद', 'ramayan': 'रामायण', 'ramayana': 'रामायण',
  'ramcharitmanas': 'रामचरितमानस', 'manas': 'मानस', 'mahabharat': 'महाभारत', 'mahabharata': 'महाभारत', 'kabir': 'कबीर', 'sagar': 'सागर',
  'bijak': 'बीजक', 'quran': 'कुरान', 'kuran': 'कुरान', 'kuraan': 'कुरान', 'bible': 'बाइबल', 'baibal': 'बाइबल', 'guru': 'गुरु',
  'nanak': 'नानक', 'upanishad': 'उपनिषद', 'gyan': 'ज्ञान', 'ganga': 'गंगा', 'valmiki': 'वाल्मीकि', 'ghat': 'घट', 'mansoor': 'मंसूर',
  'hanuman': 'हनुमान', 'chalisa': 'चालीसा', 'durga': 'दुर्गा', 'saptashati': 'सप्तशती', 'gurbani': 'गुरबाणी', 'sankshipt': 'संक्षिप्त',
};

const _stop = {
  'pdf', 'de', 'do', 'dedo', 'dena', 'chahiye', 'chaiye', 'ki', 'ka', 'ke', 'kaha', 'kahan', 'kidhar', 'he', 'hai', 'h', 'bhai', 'khol', 'kholo',
  'kholde', 'open', 'dikhao', 'dikha', 'dikhado', 'mujhe', 'muje', 'please', 'plz', 'the', 'of', 'me', 'mein', 'main', 'pe', 'par', 'karo', 'kar', 'wala',
  'wali', 'vala', 'vali', 'shrimad', 'shri', 'sri', 'find', 'locate', 'show', 'give', 'want', 'i', 'a', 'an', 'is', 'where', 'app', 'ye', 'yeh',
  'की', 'का', 'के', 'है', 'हैं', 'दो', 'दे', 'दें', 'देना', 'चाहिए', 'खोलो', 'खोल', 'खोलें', 'कहाँ', 'कहां', 'कहा', 'भाई', 'मुझे', 'दिखाओ', 'दिखा', 'में', 'पर',
  'पीडीएफ', 'वाली', 'वाला', 'श्री', 'श्रीमद', 'करो', 'किधर', 'ढूंढो', 'ढूँढो', 'pdfs',
};

final _pdfRe = RegExp(r'pdf|पीडीएफ|पी\.?डी\.?एफ', caseSensitive: false);
final _openRe = RegExp(r'khol|open|dikha|kaha|kahan|kidhar|dhund|dhoond|find|locate|खोल|दिखा|कहाँ|कहां|कहा|किधर|ढूं?ढ|ढूँढ', caseSensitive: false);
final _pick1 = RegExp(r'^(1|१|one|pehla|pahla|first|highlight|हाईलाइट|हाइलाइट|पहला)', caseSensitive: false);
final _pick2 = RegExp(r'^(2|२|two|dusra|doosra|second|original|orignal|ओरिजिनल|मूल|दूसरा)', caseSensitive: false);

/// Devanagari / Latin text folded for loose matching (matras, nukta, halant, anusvara).
String foldName(String s) {
  var t = s.toLowerCase();
  t = t.replaceAll(RegExp('[\u094D\u093C\u0902\u0901\u200C\u200D]'), '');
  t = t.replaceAll('\u0940', '\u093F').replaceAll('\u0942', '\u0941').replaceAll('ण', 'न');
  return t.replaceAll(RegExp(r'[\s\p{P}\p{S}]+', unicode: true), '');
}

List<String> _stems(String q) {
  final toks = q.toLowerCase().replaceAll(RegExp(r'[\p{P}\p{S}]+', unicode: true), ' ').split(RegExp(r'\s+')).where((t) => t.isNotEmpty && !_stop.contains(t)).toList();
  final out = <String>[];
  for (final t in toks) {
    final f = foldName(_translit[t] ?? t);
    if (f.length >= 2 && !out.contains(f)) out.add(f);
  }
  return out;
}

T? _best<T>(List<T> items, String Function(T) name, List<String> stems) {
  T? best;
  var bs = 0, bl = 1 << 30;
  for (final it in items) {
    final n = foldName(name(it));
    if (n.isEmpty) continue;
    var s = 0;
    for (final st in stems) {
      if (n.contains(st)) s++;
    }
    if (s == 0) continue;
    if (s > bs || (s == bs && n.length < bl)) {
      best = it;
      bs = s;
      bl = n.length;
    }
  }
  return best;
}

class LocalIntents {
  LocalIntents._();

  static List<ChatAction> pdfChoices(Granth g) => [
    ChatAction(kind: 'pdf_highlight', label: '1) Highlight वाली PDF बनाएं', granthId: g.id, title: g.title),
    if (g.granthUrl.startsWith('http')) ChatAction(kind: 'pdf_original', label: '2) Original PDF खोलें', granthId: g.id, url: g.granthUrl, title: g.title),
  ];

  /// The app's own answer to [q], or null to ask the AI as usual.
  static LocalReply? reply(String q, {required List<Granth> granths, required List<Topic> topics, required List<Praman> pramans, List<ChatAction> lastActions = const []}) {
    final text = q.trim();
    if (text.isEmpty || text.length > 160) return null;
    final low = text.toLowerCase().replaceAll(RegExp(r'^[\s(]+'), '');
    final hi = lastActions.where((a) => a.kind == 'pdf_highlight').firstOrNull;
    final orig = lastActions.where((a) => a.kind == 'pdf_original').firstOrNull;
    if (hi != null && text.length <= 30) {
      if (_pick1.hasMatch(low)) {
        return LocalReply("ठीक है — '${hi.title}' की Highlight वाली PDF ऐप में बनाई जा रही है। तैयार होते ही नीचे 'PDF खोलें' दिखेगा।",
            [ChatAction(kind: 'pdf_highlight', label: 'Highlight वाली PDF बनाएं', granthId: hi.granthId, title: hi.title, auto: true)]);
      }
      if (_pick2.hasMatch(low)) {
        if (orig == null) return LocalReply("'${hi.title}' की Original PDF अभी उपलब्ध नहीं है। Highlight वाली PDF बना सकते हैं।", [hi]);
        return LocalReply("यह रही '${orig.title}' की Original PDF — यहाँ से ऐप में ही खोलें।",
            [ChatAction(kind: 'pdf_original', label: 'Original PDF खोलें', granthId: orig.granthId, url: orig.url, title: orig.title, auto: true)]);
      }
    }
    final wantsPdf = _pdfRe.hasMatch(text);
    final wantsOpen = _openRe.hasMatch(text);
    if (!wantsPdf && !wantsOpen) return null;
    final stems = _stems(text);
    if (wantsPdf) {
      final g = stems.isEmpty ? null : _best<Granth>(granths, (g) => g.title, stems);
      if (g != null) {
        final opts = pdfChoices(g);
        final body = opts.length > 1
            ? "'${g.title}' की कौन सी PDF चाहिए?\n1) Highlight वाली PDF — प्रमाण हाईलाइट के साथ, ऐप में बनेगी\n2) Original PDF — मूल ग्रंथ"
            : "'${g.title}' की Highlight वाली PDF ऐप में बना सकते हैं (इसकी Original PDF अभी उपलब्ध नहीं है)।";
        return LocalReply(body, opts);
      }
      if (!wantsOpen) return null;
    }
    for (final (name, keys, route) in kAppSections) {
      if (keys.any((k) => low.contains(k))) return _confirm(name, route);
    }
    if (stems.isEmpty) return null;
    final g = _best<Granth>(granths, (g) => g.title, stems);
    if (g != null) return _confirm(g.title, '#/pramans?granth=${Uri.encodeQueryComponent(g.id)}');
    final t = _best<Topic>(topics, (t) => t.title, stems);
    if (t != null) return _confirm(t.title, '#/pramans?topic=${Uri.encodeQueryComponent(t.id)}');
    final p = _best<Praman>(pramans, (p) => p.title, stems);
    if (p != null) return _confirm(p.title, '#/pramans?id=${Uri.encodeQueryComponent(p.id)}');
    return null;
  }

  static LocalReply _confirm(String name, String route) => LocalReply("क्या आप '$name' खोलना चाहते हैं?", [ChatAction(kind: 'open', label: 'खोलें', route: route, title: name)]);
}
