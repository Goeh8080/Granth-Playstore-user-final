/// Dec 5 content manifest — `GET {ADMIN_BASE}/content/manifest.json`
///
/// Primary source for admin-editable lists (aarti, bhakti bodh books, counter
/// images, granth PDFs, logo pack). `/config.json` is only a legacy fallback
/// when a section is missing. Empty / missing = bundled content. The endpoint is
/// not deployed yet, so the fallback must always work.
///
/// Contract: schema 1, ETag / 304, Cache-Control max-age 300.
/// Logo pack: `sections.logo.settings.pack` is `default` or `gold_rim`
/// (fallback: `sections.logo.pack`). Missing → `default`. `sections.logo.mode`
/// is ignored. Shine is always on, except on the Counter page.
/// Pack `gold_rim` uses `pack_icons` URLs when present, else the bundled
/// gold_rim tiles (the server list is empty today), else the media manifest,
/// else the painted vector with a drawn gold rim.
library;

import 'dart:async';
import 'dart:convert';
import '../util/io.dart';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config.dart' show kAdminBase;
import '../widgets/icon_v3_style.dart';
import 'admin_media.dart';
import 'media_manifest.dart';
import 'storage.dart';

const String kContentManifestUrl = String.fromEnvironment(
  'CONTENT_MANIFEST_URL',
  defaultValue: '$kAdminBase/content/manifest.json',
);

/// Official aarti slot ids. Older ids (`morning` / `noon` / `evening`, or `aarti`) are aliases.
const kAartiSlotIds = ['manglacharan', 'nitya_niyam', 'asur_nikandan', 'sandhya_aarti'];
const kAartiIdAlias = {
  'morning': 'nitya_niyam',
  'noon': 'asur_nikandan',
  'evening': 'sandhya_aarti',
  'nityaniyam': 'nitya_niyam',
  'asurnikandan': 'asur_nikandan',
  'sandhyaaarti': 'sandhya_aarti',
};

String canonAartiId(String id) => kAartiIdAlias[id] ?? id;

class ContentFile {
  const ContentFile({required this.id, required this.url, this.mime = '', this.size = 0, this.sha256 = '', this.width, this.height});
  final String id, url, mime, sha256;
  final int size;
  final int? width, height;
}

class ContentItem {
  const ContentItem({
    required this.id,
    required this.title,
    this.text = '',
    this.order = 0,
    this.audio,
    this.image,
    this.pdf,
    this.streamUrl,
    this.youtubeUrl,
    this.file,
    this.cover,
  });
  final String id, title, text;
  final int order;
  final ContentFile? audio, image, pdf;
  final String? streamUrl, youtubeUrl, file, cover;
}

class LogoPackIcon {
  const LogoPackIcon({required this.pack, required this.target, required this.url, this.sha256 = ''});
  final String pack, target, url, sha256;
}

/// Manifest `sections.terms` (omitted when empty — use [bundled]).
class TermsDoc {
  const TermsDoc({this.title = kBundledTermsTitle, this.body = kBundledTermsBody, this.updatedAt = ''});
  final String title;
  final String body;
  final String updatedAt;
  bool get hasBody => body.trim().isNotEmpty;
  static const bundled = TermsDoc();
}

const kBundledTermsTitle = 'नियम और शर्तें';

const kBundledTermsBody = '''ग्रंथ प्रबंधन इस्तेमाल करके आप ये शर्तें मानते हैं। न मानें तो कृपया ऐप का उपयोग न करें।

## 1. ऐप क्या है
यह एक निःशुल्क, गैर-व्यावसायिक पाठक-ऐप है, जो सत ग्रंथों के प्रमाण (पन्नों के चित्र) सूचीबद्ध करता है और खोजने, पढ़ने, PDF बनाने और AI से प्रश्न पूछने की सुविधा देता है।

## 2. आपकी ज़िम्मेदारी
- ऐप का उपयोग कानूनी और सम्मानजनक ढंग से करें; “सामुदायिक/उपयोग दिशानिर्देश” मानें।
- सामग्री का प्रयोग निजी अध्ययन और धार्मिक/शैक्षिक चर्चा के लिए करें। बिना अनुमति व्यावसायिक बिक्री या पुनर्प्रकाशन न करें।
- ऐप के सर्वरों पर अत्यधिक अनुरोध भेजकर या उन्हें तोड़कर उन्हें नुक़सान न पहुँचाएँ।

## 3. सामग्री
ग्रंथों की सामग्री मूल लेखकों/प्रकाशकों की है और स्रोत कैटलॉग से ली गई है। विवरण “सामग्री और कॉपीराइट नीति” में है।

## 4. उपलब्धता और बदलाव
ऐप “जैसा है, जैसा उपलब्ध है” के आधार पर दिया गया है। सामग्री, सुविधाएँ और सर्वर बिना सूचना बदल या बंद हो सकते हैं। AI की सुविधा कभी भी रोकी जा सकती है।

## 5. उत्तरदायित्व की सीमा
कानून जितनी अनुमति देता है, उतना, ऐप के उपयोग से हुई किसी हानि, ग़लत उत्तर या सामग्री की अशुद्धि के लिए निर्माता उत्तरदायी नहीं होगा। विवरण “अस्वीकरण” में है।

## 6. लागू कानून
इन शर्तों पर भारत का कानून लागू होगा।

## 7. संपर्क
प्रश्न या शिकायत के लिए “शिकायत और संपर्क” देखें।
''';

class ParsedContent {
  const ParsedContent({
    this.schema = 1,
    this.revision = 0,
    this.bhaktiItems = const [],
    this.books = const [],
    this.playerImage,
    this.aartiItems = const [],
    this.counterItems = const [],
    this.counterTheme = 'system',
    this.granthPdfs = const [],
    this.logoMode = 'shiny',
    this.logoPack = 'default',
    this.packIcons = const {},
    this.custom = const {},
    this.hasLogo = false,
    this.hasAarti = false,
    this.hasCounter = false,
    this.hasBhakti = false,
    this.hasPdfs = false,
    this.terms,
    this.hasTerms = false,
    this.aiSuggestionItems = const [],
    this.aiShowCount = 5,
    this.hasAiSuggestions = false,
  });

  final int schema, revision;
  final List<ContentItem> bhaktiItems;
  final List<BhaktiBookCfg> books;
  final ContentFile? playerImage;
  final List<ContentItem> aartiItems;
  final List<ContentItem> counterItems;
  final String counterTheme; // light | dark | system
  final List<GranthPdfCfg> granthPdfs;
  final String logoMode; // normal | shiny
  final String logoPack; // default | gold_rim
  final Map<String, LogoPackIcon> packIcons;
  final Map<String, List<ContentItem>> custom;
  final bool hasLogo, hasAarti, hasCounter, hasBhakti, hasPdfs;
  final TermsDoc? terms;
  final bool hasTerms;

  /// `sections.ai_suggestions.items` (question text is [ContentItem.title]).
  final List<ContentItem> aiSuggestionItems;
  /// `settings.show_count`, default 5 (invalid / missing → 5).
  final int aiShowCount;
  final bool hasAiSuggestions;

  static const empty = ParsedContent();

  bool get logoShiny => true; // shine is always on; logo.mode is ignored
  bool get logoGoldRim => logoPack == 'gold_rim';
}

ContentFile? _file(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'] is String ? (raw['id'] as String).trim() : '';
  final url = parseHttpsUrl(raw['url'], max: 1000);
  if (url == null) return null;
  final mime = raw['mime'] is String ? (raw['mime'] as String).trim() : '';
  final sha = raw['sha256'] is String ? (raw['sha256'] as String).trim() : '';
  final size = raw['size'] is num ? (raw['size'] as num).toInt() : 0;
  final w = raw['width'] is num ? (raw['width'] as num).toInt() : null;
  final h = raw['height'] is num ? (raw['height'] as num).toInt() : null;
  return ContentFile(id: id.isEmpty ? url : id, url: url, mime: mime, sha256: sha, size: size, width: w, height: h);
}

final _itemId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

Map<String, dynamic>? _map(Object? v) => v is Map ? Map<String, dynamic>.from(v.map((k, val) => MapEntry('$k', val))) : null;

List<ContentItem> _items(Object? raw, {int cap = 300, bool aartiSlots = false}) {
  if (raw is! List) return const [];
  final out = <ContentItem>[];
  for (final e in raw) {
    if (e is! Map) continue;
    var id = e['id'] is String ? (e['id'] as String).trim() : '';
    if (aartiSlots) id = canonAartiId(id);
    if (!_itemId.hasMatch(id)) continue;
    final title = e['title'] is String ? (e['title'] as String).trim() : '';
    var text = e['text'] is String ? (e['text'] as String).trim() : '';
    if (text.length > 20000) text = text.substring(0, 20000);
    final order = e['order'] is num ? (e['order'] as num).toInt() : out.length;
    final stream = parseHttpsUrl(e['stream_url'] ?? e['streamUrl'], max: 1000);
    final yt = parseHttpsUrl(e['youtube_url'] ?? e['youtubeUrl'], max: 1000);
    final file = e['file'];
    String? fileRef;
    if (file is String && file.trim().isNotEmpty) {
      fileRef = parseHttpsUrl(file, max: 1000) ?? (file.startsWith('bundled:') || file.startsWith('assets/') ? file.trim() : null);
    } else if (file is Map) {
      fileRef = parseHttpsUrl(file['url'], max: 1000);
    }
    final audio = _file(e['audio']);
    // Empty aarti slot (no title, no audio, no stream, no file) is omitted — use bundled.
    if (aartiSlots && title.isEmpty && audio == null && stream == null && fileRef == null && yt == null) continue;
    if (!aartiSlots && (title.isEmpty || title.length > 120)) continue;
    out.add(ContentItem(
      id: id,
      title: title,
      text: text,
      order: order,
      audio: audio,
      image: _file(e['image']),
      pdf: _file(e['pdf']),
      streamUrl: stream ?? audio?.url ?? (fileRef != null && fileRef.startsWith('https://') ? fileRef : null),
      youtubeUrl: yt,
      file: fileRef,
      cover: parseFileOrUrl(e['cover']),
    ));
    if (out.length >= cap) break;
  }
  out.sort((a, b) => a.order.compareTo(b.order));
  return out;
}

/// Tolerant: a bad document → null (keep the last good cache). Missing sections stay empty (= bundled).
ParsedContent? parseContentManifest(Object? raw) {
  if (raw is! Map) return null;
  final sections = _map(raw['sections']) ?? const {};
  final bb = _map(sections['bhakti_bodh']);
  final aarti = _map(sections['aarti']);
  final counter = _map(sections['counter_images']);
  final pdfs = _map(sections['granth_pdfs']);
  final logo = _map(sections['logo']);

  final themeRaw = _map(counter?['settings'])?['theme_mode'] ?? _map(counter?['settings'])?['theme'];
  final counterTheme = parseCounterTheme(themeRaw);

  const logoMode = 'shiny';
  var logoPack = 'default';
  final packIcons = <String, LogoPackIcon>{};
  var hasLogo = logo != null;
  if (logo != null) {
    final s = _map(logo['settings']) ?? const {};
    // sections.logo.settings.pack wins; sections.logo.pack is the fallback. mode is ignored.
    logoPack = parseLogoPack(s['pack'] ?? logo['pack']) ?? 'default';
    final icons = logo['pack_icons'];
    if (icons is List) {
      for (final e in icons) {
        if (e is! Map) continue;
        final pack = e['pack'] is String ? (e['pack'] as String).trim() : 'gold_rim';
        final target = e['target'] is String ? (e['target'] as String).trim() : '';
        final url = parseHttpsUrl(e['url'], max: 1000);
        if (target.isEmpty || url == null) continue;
        packIcons[target] = LogoPackIcon(pack: pack, target: target, url: url, sha256: e['sha256'] is String ? e['sha256'] as String : '');
      }
    }
  }

  final granth = <GranthPdfCfg>[];
  for (final it in _items(pdfs?['items'], cap: 300)) {
    final url = it.pdf?.url ?? parseHttpsUrl(it.file);
    if (url == null || it.title.isEmpty) continue;
    granth.add(GranthPdfCfg(id: it.id, title: it.title, url: url, description: it.text));
  }

  final books = <BhaktiBookCfg>[];
  final rawBooks = bb?['books'];
  if (rawBooks is List) {
    for (final e in rawBooks) {
      final b = parseBhaktiBook(e);
      if (b != null) books.add(b);
      if (books.length >= 300) break;
    }
  }
  // Items that carry a PDF also count as books.
  if (books.isEmpty) {
    for (final it in _items(bb?['items'], cap: 300)) {
      final url = it.pdf?.url;
      if (url == null) continue;
      final parsed = parseBhaktiBook({'id': it.id, 'title': it.title, 'pdf': url, 'cover': it.cover});
      if (parsed != null) books.add(parsed);
    }
  }

  TermsDoc? terms;
  var hasTerms = false;
  final termsSec = _map(sections['terms']);
  if (termsSec != null) {
    hasTerms = true;
    final s = _map(termsSec['settings']) ?? const {};
    String str(Object? a, Object? b) {
      final v = a ?? b;
      return v is String ? v.trim() : '';
    }
    final title = str(termsSec['title'], s['title']);
    final body = str(termsSec['body'], s['body']);
    final updated = str(termsSec['updated_at'], s['updated_at']);
    if (body.isNotEmpty) {
      terms = TermsDoc(title: title.isEmpty ? kBundledTermsTitle : title, body: body, updatedAt: updated);
    }
  }

  final aiSug = _map(sections['ai_suggestions']);
  final aiSuggestionItems = _items(aiSug?['items'], cap: 400);
  final showRaw = _map(aiSug?['settings'])?['show_count'];
  final aiShowCount = showRaw is num && showRaw.toInt() >= 1 ? showRaw.toInt() : 5;

  final custom = <String, List<ContentItem>>{};
  sections.forEach((id, val) {
    if (!id.startsWith('x_') || val is! Map) return;
    if (!RegExp(r'^x_[a-z0-9_]{2,28}$').hasMatch(id)) return;
    custom[id] = _items(val['items'], cap: 200);
  });

  final schema = raw['schema'] is num ? (raw['schema'] as num).toInt() : 1;
  final revision = raw['revision'] is num ? (raw['revision'] as num).toInt() : 0;
  return ParsedContent(
    schema: schema == 0 ? 1 : schema,
    revision: revision,
    bhaktiItems: _items(bb?['items'], cap: 300),
    books: books,
    playerImage: _file(_map(bb?['settings'])?['player_image'] ?? _map(bb?['settings'])?['player_artwork']),
    aartiItems: _items(aarti?['items'] ?? aarti?['slots'], cap: 24, aartiSlots: true),
    counterItems: _items(counter?['items'], cap: 100),
    counterTheme: counterTheme,
    granthPdfs: granth,
    logoMode: logoMode,
    logoPack: logoPack,
    packIcons: packIcons,
    custom: custom,
    hasLogo: hasLogo,
    hasAarti: aarti != null,
    hasCounter: counter != null,
    hasBhakti: bb != null,
    hasPdfs: pdfs != null,
    terms: terms,
    hasTerms: hasTerms,
    aiSuggestionItems: aiSuggestionItems,
    aiShowCount: aiShowCount,
    hasAiSuggestions: aiSug != null,
  );
}

class ContentManifest extends ChangeNotifier {
  ContentManifest({Dio? dio, this.url = kContentManifestUrl}) : _dio = dio;
  static ContentManifest I = ContentManifest();

  static const kBody = 'granth-content-manifest';
  static const kEtag = 'granth-content-manifest-etag';

  final String url;
  Dio? _dio;
  ParsedContent _m = ParsedContent.empty;
  bool _loaded = false;
  Future<void>? _busy;
  DateTime? _last;

  ParsedContent get current {
    if (!_loaded) _loadSaved();
    return _m;
  }

  void _loadSaved() {
    _loaded = true;
    try {
      final raw = Store.I.getString(kBody);
      if (raw != null && raw.isNotEmpty) {
        _m = parseContentManifest(jsonDecode(raw)) ?? ParsedContent.empty;
        _applyLogoStyle();
      }
    } catch (_) {}
  }

  bool get logoShiny => current.logoShiny;
  bool get logoGoldRim => current.logoGoldRim;
  String get counterTheme => current.counterTheme;
  String? get playerImageUrl => current.playerImage?.url;

  String? packIconUrl({String? folderPath, String? iconKey}) {
    if (!current.logoGoldRim) return null;
    final icons = current.packIcons;
    for (final t in [
      if (folderPath != null && folderPath.isNotEmpty) 'folder:$folderPath@gold_rim',
      if (iconKey != null && iconKey.isNotEmpty) 'key:$iconKey@gold_rim',
    ]) {
      final u = icons[t]?.url;
      if (u != null) return u;
    }
    return null;
  }

  ({String? image, ManifestVideo? video, String? poster}) logoFor({String? folderPath, String? iconKey}) {
    final gold = packIconUrl(folderPath: folderPath, iconKey: iconKey);
    final base = MediaManifest.I.logoFor(folderPath: folderPath, iconKey: iconKey);
    if (gold != null) return (image: gold, video: base.video, poster: base.poster ?? gold);
    if (current.logoGoldRim) {
      final asset = bundledGoldRimAsset(iconKey);
      if (asset != null) return (image: asset, video: base.video, poster: base.poster ?? asset);
    }
    return base;
  }

  String? get counterHeroUrl {
    final items = current.counterItems.where((e) => e.image?.url != null).toList();
    return items.isEmpty ? null : items.first.image!.url;
  }

  List<CounterDeityCfg> get counterDeities {
    final items = current.counterItems.where((e) => e.image?.url != null).toList();
    final fromRemote = items.length > 1 ? items.sublist(1, items.length > 7 ? 7 : items.length) : const <ContentItem>[];
    return [
      for (var i = 0; i < 6; i++)
        i < fromRemote.length
            ? CounterDeityCfg(id: fromRemote[i].id, asset: kBundledCounterDeities[i].asset, url: fromRemote[i].image!.url, frame: kBundledCounterDeities[i].frame)
            : kBundledCounterDeities[i],
    ];
  }

  List<GranthPdfCfg> granthPdfs() {
    if (current.granthPdfs.isNotEmpty) return current.granthPdfs;
    return const [];
  }

  List<BhaktiBookCfg> books() => current.books;

  /// Live `sections.terms`, or the bundled fallback when the section is omitted / empty.
  TermsDoc termsDoc() => (current.hasTerms && current.terms != null && current.terms!.hasBody) ? current.terms! : TermsDoc.bundled;

  /// Titles from `sections.ai_suggestions.items` (empty → caller uses bundled fallback).
  List<String> aiSuggestionTitles() => [for (final e in current.aiSuggestionItems) if (e.title.trim().isNotEmpty) e.title.trim()];

  /// `settings.show_count`, or 5 when the section is missing / the value is invalid.
  int aiShowCount() => current.aiShowCount < 1 ? 5 : current.aiShowCount;

  List<ContentItem> aartiSlots() => current.aartiItems;

  List<ContentItem> bhaktiAudioItems() => current.bhaktiItems.where((e) => e.audio != null || (e.streamUrl != null && e.streamUrl!.isNotEmpty)).toList();

  /// `/config.json` legacy keys fill only sections the manifest did not provide.
  void applyLegacy({String? logoMode, String? logoPack, CounterCfg? counter, BhaktiBodhCfg? bhakti, List<GranthPdfCfg>? granthPdfs}) {
    if (!_loaded) _loadSaved();
    var m = _m;
    var changed = false;
    if (!m.hasLogo && logoPack != null) {
      m = ParsedContent(
        schema: m.schema, revision: m.revision,
        bhaktiItems: m.bhaktiItems, books: m.books, playerImage: m.playerImage,
        aartiItems: m.aartiItems, counterItems: m.counterItems, counterTheme: m.counterTheme,
        granthPdfs: m.granthPdfs, packIcons: m.packIcons, custom: m.custom,
        hasAarti: m.hasAarti, hasCounter: m.hasCounter, hasBhakti: m.hasBhakti, hasPdfs: m.hasPdfs,
        logoMode: 'shiny',
        logoPack: logoPack,
        hasLogo: false,
        terms: m.terms, hasTerms: m.hasTerms, aiSuggestionItems: m.aiSuggestionItems, aiShowCount: m.aiShowCount, hasAiSuggestions: m.hasAiSuggestions,
      );
      changed = true;
    }
    if (!m.hasCounter && counter != null) {
      m = ParsedContent(
        schema: m.schema, revision: m.revision,
        bhaktiItems: m.bhaktiItems, books: m.books, playerImage: m.playerImage,
        aartiItems: m.aartiItems, granthPdfs: m.granthPdfs,
        logoMode: m.logoMode, logoPack: m.logoPack, packIcons: m.packIcons, custom: m.custom,
        hasLogo: m.hasLogo, hasAarti: m.hasAarti, hasBhakti: m.hasBhakti, hasPdfs: m.hasPdfs,
        counterTheme: counter.theme == 'auto' ? 'system' : counter.theme,
        counterItems: [
          if (counter.heroUrl != null) ContentItem(id: 'hero', title: 'hero', image: ContentFile(id: 'hero', url: counter.heroUrl!)),
          for (final d in counter.deities)
            if (d.url != null) ContentItem(id: d.id, title: d.id, image: ContentFile(id: d.id, url: d.url!)),
        ],
        hasCounter: false,
        terms: m.terms, hasTerms: m.hasTerms, aiSuggestionItems: m.aiSuggestionItems, aiShowCount: m.aiShowCount, hasAiSuggestions: m.hasAiSuggestions,
      );
      changed = true;
    }
    if (!m.hasBhakti && bhakti != null) {
      m = ParsedContent(
        schema: m.schema, revision: m.revision,
        counterItems: m.counterItems, counterTheme: m.counterTheme,
        aartiItems: m.aartiItems, granthPdfs: m.hasPdfs ? m.granthPdfs : (bhakti.granthPdfs.isNotEmpty ? bhakti.granthPdfs : m.granthPdfs),
        logoMode: m.logoMode, logoPack: m.logoPack, packIcons: m.packIcons, custom: m.custom,
        hasLogo: m.hasLogo, hasAarti: m.hasAarti, hasCounter: m.hasCounter, hasPdfs: m.hasPdfs,
        books: bhakti.books.isNotEmpty ? bhakti.books : m.books,
        playerImage: m.playerImage ?? (bhakti.playerArtwork != null ? ContentFile(id: 'player', url: bhakti.playerArtwork!) : null),
        bhaktiItems: [
          for (final a in bhakti.aarti)
            ContentItem(id: canonAartiId(a.id), title: a.title, text: a.time, streamUrl: a.streamUrl, youtubeUrl: a.youtubeUrl, file: a.asset),
        ],
        hasBhakti: false,
        terms: m.terms, hasTerms: m.hasTerms, aiSuggestionItems: m.aiSuggestionItems, aiShowCount: m.aiShowCount, hasAiSuggestions: m.hasAiSuggestions,
      );
      changed = true;
    }
    if (!m.hasPdfs && granthPdfs != null && granthPdfs.isNotEmpty) {
      m = ParsedContent(
        schema: m.schema, revision: m.revision,
        bhaktiItems: m.bhaktiItems, books: m.books, playerImage: m.playerImage,
        aartiItems: m.aartiItems, counterItems: m.counterItems, counterTheme: m.counterTheme,
        logoMode: m.logoMode, logoPack: m.logoPack, packIcons: m.packIcons, custom: m.custom,
        hasLogo: m.hasLogo, hasAarti: m.hasAarti, hasCounter: m.hasCounter, hasBhakti: m.hasBhakti,
        granthPdfs: granthPdfs,
        hasPdfs: false,
        terms: m.terms, hasTerms: m.hasTerms, aiSuggestionItems: m.aiSuggestionItems, aiShowCount: m.aiShowCount, hasAiSuggestions: m.hasAiSuggestions,
      );
      changed = true;
    }
    if (!changed) {
      _applyLogoStyle();
      return;
    }
    _m = m;
    _applyLogoStyle();
    notifyListeners();
  }

  Future<void> refresh({bool force = false}) => _busy ??= _refresh(force).whenComplete(() => _busy = null);

  Future<void> _refresh(bool force) async {
    if (!_loaded) _loadSaved();
    if (_dio == null && !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    final now = DateTime.now();
    if (!force && _last != null && now.difference(_last!) < const Duration(minutes: 5)) return;
    _last = now;
    try {
      final dio = _dio ??= Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 10)));
      final etag = Store.I.getString(kEtag);
      final r = await dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          headers: {if (etag != null && etag.isNotEmpty) 'If-None-Match': etag},
          validateStatus: (s) => s == 200 || s == 304,
        ),
      );
      if (r.statusCode == 304) return;
      final text = r.data ?? '';
      final p = parseContentManifest(jsonDecode(text));
      if (p == null) return;
      _m = p;
      _applyLogoStyle();
      await Store.I.setString(kBody, text);
      final e = r.headers.value('etag');
      if (e != null) await Store.I.setString(kEtag, e);
      notifyListeners();
    } catch (_) {
      // Not deployed yet: bundled + any legacy config.json fallback stay in effect.
    }
  }

  void _applyLogoStyle() {
    GranthIconStyle.shimmerEnabled = true;
    GranthIconStyle.pack = _m.logoPack;
    GranthIconStyle.shimmerPeriod = const Duration(milliseconds: 2500);
    IconV3Cache.clear();
  }

  @visibleForTesting
  void debugSet(ParsedContent m) {
    _loaded = true;
    _m = m;
    _applyLogoStyle();
    notifyListeners();
  }

  @visibleForTesting
  void debugReset() {
    _loaded = true;
    _m = ParsedContent.empty;
    _last = null;
    _applyLogoStyle();
    notifyListeners();
  }
}
