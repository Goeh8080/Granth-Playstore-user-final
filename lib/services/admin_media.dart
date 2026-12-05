import 'api.dart' show kDefaultAppShareUrl;

/// An https URL (no quotes, ≤ [max] chars) or null.
String? parseHttpsUrl(Object? v, {int max = 500}) {
  if (v is! String) return null;
  final s = v.trim();
  if (s.length < 12 || s.length > max) return null;
  final u = Uri.tryParse(s);
  if (u == null || u.scheme != 'https' || u.host.isEmpty || u.host.contains(' ')) return null;
  return s;
}

/// Legacy `logo.mode` / `ui.logo_mode`. Ignored by the app (shine is always on).
String? parseLogoMode(Object? v) => v == 'normal' || v == 'shiny' ? v as String : null;

/// `sections.logo.settings.pack` (fallback `sections.logo.pack`) / legacy `ui.logo_pack`: `default` | `gold_rim`. Missing → `default`.
/// Legacy aliases: `classic` → default, `glossy` → gold_rim, `new` → gold_rim, `normal` → default.
String? parseLogoPack(Object? v) {
  if (v == 'gold_rim' || v == 'glossy' || v == 'new') return 'gold_rim';
  if (v == 'default' || v == 'classic' || v == 'normal') return 'default';
  return null;
}

/// `ui.share_url` or the bundled closed-testing link.
String parseShareUrl(Object? v) => parseHttpsUrl(v) ?? kDefaultAppShareUrl;

/// `counter_images.settings.theme_mode` / legacy `counter.theme`: `light` | `dark` | `system`.
String parseCounterTheme(Object? v) {
  if (v == 'light' || v == 'dark' || v == 'system') return v as String;
  if (v == 'auto') return 'system';
  return 'system';
}

class CounterDeityCfg {
  const CounterDeityCfg({required this.id, required this.asset, this.url, this.frame = 'lotus'});
  final String id;
  final String asset;
  final String? url;
  final String frame; // lotus | sun
}

class CounterCfg {
  const CounterCfg({
    this.theme = 'system',
    this.sound = true,
    this.haptic = true,
    this.heroUrl,
    this.deities = kBundledCounterDeities,
  });
  final String theme;
  final bool sound;
  final bool haptic;
  final String? heroUrl;
  final List<CounterDeityCfg> deities;

  static const fallback = CounterCfg();
}

const kBundledCounterHero = 'assets/brand/counter/hero.png';
const kBundledCounterCorner = 'assets/brand/counter/corner.png';

const kBundledCounterDeities = [
  CounterDeityCfg(id: 'brahma_savitri', asset: 'assets/brand/counter/deity_brahma_savitri.png', frame: 'lotus'),
  CounterDeityCfg(id: 'ganesha', asset: 'assets/brand/counter/deity_ganesha.png', frame: 'lotus'),
  CounterDeityCfg(id: 'vishnu_lakshmi', asset: 'assets/brand/counter/deity_vishnu_lakshmi.png', frame: 'lotus'),
  CounterDeityCfg(id: 'durga', asset: 'assets/brand/counter/deity_durga.png', frame: 'lotus'),
  CounterDeityCfg(id: 'shiva_parvati', asset: 'assets/brand/counter/deity_shiva_parvati.png', frame: 'lotus'),
  CounterDeityCfg(id: 'kabir', asset: 'assets/brand/counter/deity_kabir.png', frame: 'sun'),
];

/// Older manifests used shorter ids; map them so a missing remote image still has a bundled cut-out.
const kCounterDeityAliases = {
  'vishnu': 'vishnu_lakshmi',
  'radha_krishna': 'vishnu_lakshmi',
  'shiva': 'shiva_parvati',
  'brahma': 'brahma_savitri',
};

final _idRe = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

CounterCfg parseCounter(Map<String, dynamic>? j) {
  if (j == null) return CounterCfg.fallback;
  final sound = j['sound'] != false;
  final haptic = j['haptic'] != false;
  final theme = parseCounterTheme(j['theme']);
  final hero = parseHttpsUrl(j['hero'] ?? j['hero_url']);
  final raw = j['deities'];
  final out = <CounterDeityCfg>[];
  if (raw is List) {
    for (final e in raw) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e.map((k, v) => MapEntry('$k', v)));
      final rawId = (m['id'] is String) ? (m['id'] as String).trim() : '';
      if (!_idRe.hasMatch(rawId)) continue;
      final id = kCounterDeityAliases[rawId] ?? rawId;
      final known = kBundledCounterDeities.where((d) => d.id == id);
      final fallbackAsset = known.isEmpty ? kBundledCounterDeities.first.asset : known.first.asset;
      final frame = m['frame'] == 'sun' ? 'sun' : 'lotus';
      out.add(CounterDeityCfg(id: id, asset: fallbackAsset, url: parseHttpsUrl(m['url']), frame: frame));
      if (out.length >= 6) break;
    }
  }
  return CounterCfg(
    theme: theme,
    sound: sound,
    haptic: haptic,
    heroUrl: hero,
    deities: out.length == 6 ? out : kBundledCounterDeities,
  );
}

class AartiItemCfg {
  const AartiItemCfg({
    required this.id,
    required this.title,
    required this.time,
    this.asset,
    this.streamUrl,
    this.youtubeUrl,
  });
  final String id, title, time;
  final String? asset, streamUrl, youtubeUrl;
}

class BhaktiBookCfg {
  const BhaktiBookCfg({required this.id, required this.title, this.file = '', this.url, this.cover});
  final String id, title, file;
  final String? url, cover;
}

class GranthPdfCfg {
  const GranthPdfCfg({
    required this.id,
    required this.title,
    required this.url,
    this.author = '',
    this.description = '',
    this.cover = '',
  });
  final String id, title, url, author, description, cover;
}

class BhaktiBodhCfg {
  const BhaktiBodhCfg({
    this.playerArtwork,
    this.aarti = const [],
    this.books = const [],
    this.granthPdfs = const [],
  });
  /// https URL of the aarti player image; null = no image (the bundled default).
  final String? playerArtwork;
  final List<AartiItemCfg> aarti;
  final List<BhaktiBookCfg> books;
  final List<GranthPdfCfg> granthPdfs;

  static const fallback = BhaktiBodhCfg();
}


/// `pdf` / `cover` / `file` / `audio` may be a bare https URL or `{url, id, mime, ...}`.
String? parseFileOrUrl(Object? v) {
  if (v is String) return parseHttpsUrl(v, max: 1000);
  if (v is Map) return parseHttpsUrl(v['url'], max: 1000);
  return null;
}

/// Official book item: `{id, title, pdf, cover}`. Legacy: `{file, title, url, cover}`.
BhaktiBookCfg? parseBhaktiBook(Object? e) {
  if (e is! Map) return null;
  final m = Map<String, dynamic>.from(e.map((k, v) => MapEntry('$k', v)));
  final title = m['title'] is String ? (m['title'] as String).trim() : '';
  if (title.isEmpty || title.length > 120) return null;
  final pdf = parseFileOrUrl(m['pdf']) ?? parseHttpsUrl(m['url']);
  var file = m['file'] is String ? (m['file'] as String).trim() : '';
  if (file.isEmpty && pdf != null) {
    final segs = Uri.tryParse(pdf)?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const <String>[];
    file = segs.isEmpty ? '' : segs.last;
  }
  if (file.isEmpty) {
    final id = m['id'] is String ? (m['id'] as String).trim() : '';
    file = id.isEmpty ? '' : (id.toLowerCase().endsWith('.pdf') ? id : '$id.pdf');
  }
  if (file.isEmpty || file.length > 80) return null;
  final id = m['id'] is String && (m['id'] as String).trim().isNotEmpty
      ? (m['id'] as String).trim()
      : (file.endsWith('.pdf') ? file.substring(0, file.length - 4) : file);
  if (id.length > 64) return null;
  return BhaktiBookCfg(id: id, title: title, file: file, url: pdf, cover: parseFileOrUrl(m['cover']));
}

BhaktiBodhCfg parseBhaktiBodh(Map<String, dynamic>? j) {
  if (j == null) return BhaktiBodhCfg.fallback;
  final art = parseHttpsUrl(j['player_artwork'] ?? j['playerArtwork']);
  final aarti = <AartiItemCfg>[];
  final rawA = j['aarti'] ?? j['aartis'];
  if (rawA is List) {
    for (final e in rawA) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e.map((k, v) => MapEntry('$k', v)));
      final id = (m['id'] is String) ? (m['id'] as String).trim() : '';
      if (!_idRe.hasMatch(id)) continue;
      final title = m['title'] is String ? (m['title'] as String).trim() : '';
      if (title.isEmpty || title.length > 80) continue;
      final time = m['time'] is String ? (m['time'] as String).trim() : '';
      String? asset;
      final a = m['asset'];
      if (a == 'bundled:manglacharan' || a == 'assets/brand/aarti/manglacharan.m4a') {
        asset = 'assets/brand/aarti/manglacharan.m4a';
      }
      aarti.add(AartiItemCfg(
        id: id,
        title: title,
        time: time.length <= 40 ? time : time.substring(0, 40),
        asset: asset,
        streamUrl: parseHttpsUrl(m['stream_url'] ?? m['streamUrl'] ?? m['file_url'] ?? m['url']),
        youtubeUrl: parseHttpsUrl(m['youtube_url'] ?? m['youtubeUrl']),
      ));
      if (aarti.length >= 24) break;
    }
  }
  final books = <BhaktiBookCfg>[];
  final rawB = j['books'];
  if (rawB is List) {
    for (final e in rawB) {
      final b = parseBhaktiBook(e);
      if (b == null) continue;
      books.add(b);
      if (books.length >= 300) break;
    }
  }
  final pdfs = <GranthPdfCfg>[];
  final rawP = j['granth_pdfs'] ?? j['granthPdfs'];
  if (rawP is List) {
    for (final e in rawP) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e.map((k, v) => MapEntry('$k', v)));
      final id = (m['id'] is String) ? (m['id'] as String).trim() : '';
      final title = m['title'] is String ? (m['title'] as String).trim() : '';
      final url = parseHttpsUrl(m['url']);
      if (!_idRe.hasMatch(id) || title.isEmpty || title.length > 120 || url == null) continue;
      final author = m['author'] is String ? (m['author'] as String).trim() : '';
      final desc = m['description'] is String ? (m['description'] as String).trim() : '';
      pdfs.add(GranthPdfCfg(
        id: id,
        title: title,
        url: url,
        author: author.length <= 80 ? author : author.substring(0, 80),
        description: desc.length <= 400 ? desc : desc.substring(0, 400),
        cover: parseHttpsUrl(m['cover']) ?? '',
      ));
      if (pdfs.length >= 80) break;
    }
  }
  return BhaktiBodhCfg(playerArtwork: art, aarti: aarti, books: books, granthPdfs: pdfs);
}
