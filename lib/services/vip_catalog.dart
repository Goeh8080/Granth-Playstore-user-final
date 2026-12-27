import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config.dart' show kAdminBase, kAppKey;
import '../models/models.dart';
import '../util/io.dart';
import 'api.dart' show vipMediaPath;
import 'firebase_bridge.dart';

/// VIP (Limited) Granths from the Backend Worker's `GET /user/vip-catalog`.
///
/// The Worker returns only the VIP granths (and their pramaans) the signed-in user may see
/// (`visibility: public`, or the uid / email is on the allow list). Signed-out or non-allowed
/// users get empty lists. Everything here stays in memory only: VIP items are never written to
/// `catalog.json` or any other saved copy, and they are dropped the moment the user signs out.

bool isVipId(String id) => id.startsWith('vip_');
bool isVipPramanId(String id) => id.startsWith('vip_p_');

String _s(Object? v) => v == null ? '' : '$v'.trim();

/// Parsed VIP catalog (already mapped onto the app's Granth / Praman JSON fields).
class VipCatalog {
  const VipCatalog({this.granths = const [], this.pramans = const [], this.topics = const {}, this.authenticated = false});
  static const empty = VipCatalog();

  final List<Granth> granths;
  final List<Praman> pramans;

  /// VIP granth id → its topic text (VIP granths carry the topic as text, not a topic id).
  final Map<String, String> topics;
  final bool authenticated;

  bool get isEmpty => granths.isEmpty && pramans.isEmpty;
}

/// One VIP granth → the PHP granth shape (`title`, `imagePath`, …). Null without an id.
Granth? vipGranthFromJson(Object? raw, {int order = 0}) {
  if (raw is! Map) return null;
  final id = _s(raw['id']);
  if (id.isEmpty) return null;
  final cover = vipMediaPath(_s(raw['cover_url']).isNotEmpty ? _s(raw['cover_url']) : _s(raw['imagePath']));
  return Granth({
    'id': id,
    'title': _s(raw['name']).isNotEmpty ? _s(raw['name']) : _s(raw['title']),
    'author': _s(raw['author']),
    'description': _s(raw['description']),
    'imagePath': cover,
    'editorImagePath': '',
    'granthURL': '',
    'position': '${1000000 + order}',
    'pramanCount': '0',
    'topic': _s(raw['topic']),
    'vip': true,
    'visibility': _s(raw['visibility']),
    'created_at': _s(raw['created_at']),
    'updated_at': _s(raw['updated_at']),
  });
}

/// One VIP pramaan → the PHP praman shape (`image_path`, `granth_title`, …).
Praman? vipPramanFromJson(Object? raw) {
  if (raw is! Map) return null;
  final id = _s(raw['id']);
  if (id.isEmpty) return null;
  final image = vipMediaPath(_s(raw['image_url']).isNotEmpty ? _s(raw['image_url']) : _s(raw['image_path']));
  return Praman({
    'id': id,
    'title': _s(raw['title']),
    'description': _s(raw['description']),
    'is_favorate': '0',
    'topic_id': '',
    'granth_id': _s(raw['granth_id']),
    'image_path': image,
    'youtube_url': '',
    'topic_title': _s(raw['topic']),
    'granth_title': _s(raw['granth_name']).isNotEmpty ? _s(raw['granth_name']) : _s(raw['granth_title']),
    'granth_image': '',
    'editorImagePath': '',
    'granth_auther': '',
    'page_no': _s(raw['page_no']),
    'vip': true,
    'created_at': _s(raw['created_at']),
    'updated_at': _s(raw['updated_at']),
  });
}

/// `{authenticated, granths:[…], pramans:[…]}` → [VipCatalog]. Junk rows are skipped.
VipCatalog parseVipCatalog(Object? body) {
  Object? j = body;
  if (j is String) {
    try {
      j = jsonDecode(j);
    } catch (_) {
      return VipCatalog.empty;
    }
  }
  if (j is! Map) return VipCatalog.empty;
  final granths = <Granth>[];
  final topics = <String, String>{};
  final seenG = <String>{};
  if (j['granths'] is List) {
    for (final g in j['granths'] as List) {
      final m = vipGranthFromJson(g, order: granths.length);
      if (m == null || !seenG.add(m.id)) continue;
      granths.add(m);
      final t = _s(m.raw['topic']);
      if (t.isNotEmpty) topics[m.id] = t;
    }
  }
  final pramans = <Praman>[];
  final seenP = <String>{};
  final ids = granths.map((g) => g.id).toSet();
  if (j['pramans'] is List) {
    for (final p in j['pramans'] as List) {
      final m = vipPramanFromJson(p);
      if (m == null || !seenP.add(m.id)) continue;
      // Same rule as the PHP catalog: a pramaan whose granth is missing is dropped.
      if (m.granthId.isNotEmpty && !ids.contains(m.granthId)) continue;
      pramans.add(m);
    }
  }
  return VipCatalog(granths: granths, pramans: pramans, topics: topics, authenticated: j['authenticated'] == true);
}

String _foldTitle(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// A saved / fetched PHP catalog must never carry VIP rows (they live in memory only).
Catalog stripVip(Catalog c) {
  final hasVip = c.granths.any((g) => isVipId(g.id)) || c.pramans.any((p) => isVipId(p.id)) || c.topics.any((t) => isVipId(t.id));
  if (!hasVip) return c;
  return Catalog(
    topics: [for (final t in c.topics) if (!isVipId(t.id)) t],
    granths: [for (final g in c.granths) if (!isVipId(g.id)) g],
    pramans: [for (final p in c.pramans) if (!isVipId(p.id)) p],
    syncedAt: c.syncedAt,
  );
}

/// [baseIn] (already without hidden granths) + the VIP lists.
///
/// VIP granths / pramaans are appended (string ids `vip_g_*` / `vip_p_*` never collide with the
/// numeric PHP ids). A VIP granth whose `topic` text matches an existing topic title joins that
/// topic; any other non-empty topic becomes a new topic (`vip_t_<n>`) at the end of the list.
Catalog mergeVipCatalog(Catalog baseIn, VipCatalog vip) {
  if (vip.isEmpty) return baseIn;
  final base = stripVip(baseIn);
  final granthIds = base.granths.map((g) => g.id).toSet();
  final pramanIds = base.pramans.map((p) => p.id).toSet();
  final addG = [for (final g in vip.granths) if (!granthIds.contains(g.id)) g];
  final addP = [for (final p in vip.pramans) if (!pramanIds.contains(p.id)) p];
  if (addG.isEmpty && addP.isEmpty) return base;

  final topics = [...base.topics];
  final byTitle = <String, Topic>{for (final t in base.topics) _foldTitle(t.title): t};
  final byId = <String, Topic>{for (final t in base.topics) t.id: t};
  var maxPos = 0;
  for (final t in base.topics) {
    final n = int.tryParse(t.position) ?? 0;
    if (n > maxPos) maxPos = n;
  }
  final topicOfGranth = <String, Topic>{};
  final addedTopicIds = <String>{};
  var vipTopicNo = 0;
  for (final g in addG) {
    final text = (vip.topics[g.id] ?? _s(g.raw['topic'])).trim();
    if (text.isEmpty) continue;
    var t = byId[text] ?? byTitle[_foldTitle(text)];
    if (t == null) {
      vipTopicNo++;
      maxPos++;
      t = Topic({'id': 'vip_t_$vipTopicNo', 'title': text, 'description': '', 'position': '$maxPos', 'praman_count': '0', 'granth_count': '0'});
      topics.add(t);
      byTitle[_foldTitle(text)] = t;
      byId[t.id] = t;
      addedTopicIds.add(t.id);
    }
    topicOfGranth[g.id] = t;
  }

  final granthById = {for (final g in addG) g.id: g};
  final countByGranth = <String, int>{};
  final countByTopic = <String, int>{};
  final granthsByTopic = <String, Set<String>>{};
  final mergedP = <Praman>[];
  for (final p in addP) {
    final g = granthById[p.granthId];
    final t = topicOfGranth[p.granthId];
    final m = Praman({
      ...p.raw,
      if (g != null && p.granthTitle.isEmpty) 'granth_title': g.title,
      if (g != null) 'granth_auther': g.author,
      if (g != null) 'granth_image': g.imagePath,
      if (t != null) 'topic_id': t.id,
      if (t != null) 'topic_title': t.title,
    });
    mergedP.add(m);
    countByGranth[m.granthId] = (countByGranth[m.granthId] ?? 0) + 1;
    if (t != null) {
      countByTopic[t.id] = (countByTopic[t.id] ?? 0) + 1;
      (granthsByTopic[t.id] ??= {}).add(m.granthId);
    }
  }
  for (final g in addG) {
    final t = topicOfGranth[g.id];
    if (t != null) (granthsByTopic[t.id] ??= {}).add(g.id);
  }

  int baseCount(Topic t, String key) => int.tryParse(_s(t.raw[key])) ?? 0;
  final outTopics = [
    for (final t in topics)
      if (addedTopicIds.contains(t.id) || countByTopic.containsKey(t.id) || granthsByTopic.containsKey(t.id))
        Topic({
          ...t.raw,
          'praman_count': '${baseCount(t, 'praman_count') + (countByTopic[t.id] ?? 0)}',
          'granth_count': '${baseCount(t, 'granth_count') + (granthsByTopic[t.id]?.length ?? 0)}',
        })
      else
        t,
  ];

  return Catalog(
    topics: outTopics,
    granths: [
      ...base.granths,
      for (final g in addG) Granth({...g.raw, 'pramanCount': '${countByGranth[g.id] ?? 0}'}),
    ],
    pramans: [...base.pramans, ...mergedP],
    syncedAt: base.syncedAt,
  );
}

/// Loads the signed-in user's VIP catalog and keeps it in memory. Never throws.
class VipCatalogService extends ChangeNotifier {
  VipCatalogService({
    Dio? dio,
    String? base,
    FirebaseBridge? auth,
    Future<String?> Function()? tokenLoader,
    bool Function()? signedIn,
    String? Function()? uid,
    bool? enabled,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
               responseType: ResponseType.plain,
               validateStatus: (s) => s != null && s < 600,
             ),
           ),
       base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
       _auth = auth ?? FirebaseBridge.I,
       _tokenLoader = tokenLoader,
       _signedIn = signedIn,
       _uid = uid,
       enabled = enabled ?? (!kIsWeb ? !Platform.environment.containsKey('FLUTTER_TEST') : true);

  static VipCatalogService I = VipCatalogService();

  final Dio _dio;
  final String base;
  final FirebaseBridge _auth;
  final Future<String?> Function()? _tokenLoader;
  final bool Function()? _signedIn;
  final String? Function()? _uid;
  bool enabled;

  VipCatalog _vip = VipCatalog.empty;
  VipCatalog get vip => _vip;

  /// Uid the current VIP lists belong to.
  String? _owner;
  int _gen = 0;
  Future<void>? _running;
  bool _started = false;
  bool _wasSignedIn = false;

  bool get _in => _signedIn != null ? _signedIn() : _auth.signedIn;
  String? get _who => _uid != null ? _uid() : (_auth.uid ?? _auth.account?.email);

  /// Follows sign-in / sign-out for the whole app run, and loads now if already signed in.
  void start() {
    if (_started) return;
    _started = true;
    _wasSignedIn = _in;
    _auth.addListener(_onAuth);
    if (_wasSignedIn) unawaited(refresh());
  }

  void _onAuth() {
    final now = _in;
    if (!now) {
      _wasSignedIn = false;
      clear();
      return;
    }
    final switched = _owner != null && _who != null && _owner != _who;
    if (!_wasSignedIn || switched) {
      _wasSignedIn = true;
      if (switched) clear();
      unawaited(refresh());
      return;
    }
    _wasSignedIn = true;
  }

  /// Drops every VIP granth / pramaan at once (sign-out).
  void clear() {
    _gen++;
    _running = null;
    _owner = null;
    if (_vip.isEmpty) return;
    _vip = VipCatalog.empty;
    notifyListeners();
  }

  Map<String, String> _headers(String token) => {
    'Authorization': 'Bearer $token',
    if (kAppKey.isNotEmpty) 'X-App-Key': kAppKey.trim(),
  };

  Future<String?> _getToken() async {
    if (_tokenLoader != null) return _tokenLoader();
    if (!_auth.signedIn) return null;
    final idTok = await _auth.idToken();
    if (idTok != null && idTok.isNotEmpty) return idTok;
    return _auth.googleIdToken();
  }

  /// Fetches `GET /user/vip-catalog`. A second call while one runs joins it.
  /// 401 / 404 / timeout / offline → the lists become empty (no error shown).
  Future<void> refresh() {
    final running = _running;
    if (running != null) return running;
    final f = _doRefresh();
    _running = f;
    f.whenComplete(() {
      if (identical(_running, f)) _running = null;
    });
    return f;
  }

  Future<void> _doRefresh() async {
    if (!enabled || !_in) {
      if (!_in) clear();
      return;
    }
    final gen = _gen;
    final who = _who;
    var next = VipCatalog.empty;
    var failedSoftly = false;
    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) {
        failedSoftly = true;
      } else {
        final res = await _dio.get<String>(
          '$base/user/vip-catalog',
          options: Options(headers: _headers(token), responseType: ResponseType.plain, validateStatus: (s) => s != null && s < 600),
        );
        if (res.statusCode == 200) {
          next = parseVipCatalog(res.data);
        } else if (res.statusCode == 401 || res.statusCode == 403) {
          next = VipCatalog.empty;
        } else {
          // 404 (Worker not deployed yet) / 5xx: keep what is already shown.
          failedSoftly = true;
        }
      }
    } catch (_) {
      failedSoftly = true;
    }
    // Signed out (or switched account) while the request was on its way: throw the answer away.
    if (gen != _gen || !_in) return;
    if (failedSoftly) return;
    _owner = who;
    if (jsonEncode(_vipJson(_vip)) == jsonEncode(_vipJson(next))) return;
    _vip = next;
    notifyListeners();
  }

  static Map<String, Object?> _vipJson(VipCatalog v) => {
    'g': [for (final g in v.granths) g.raw],
    'p': [for (final p in v.pramans) p.raw],
  };

  @visibleForTesting
  void debugSet(VipCatalog v) {
    _vip = v;
    notifyListeners();
  }
}

// ---------------------------------------------------------------------------
// Tatv AI citations of VIP pramaans.
// ---------------------------------------------------------------------------

/// A VIP pramaan cited by Tatv AI, with the details the answer carried. Any user may open a
/// cited VIP pramaan, even without VIP browse access.
class VipCitation {
  const VipCitation({
    required this.id,
    this.title = '',
    this.granthId = '',
    this.granthName = '',
    this.pageNo = '',
    this.description = '',
    this.imageUrl = '',
    this.topic = '',
  });
  final String id;
  final String title;
  final String granthId;
  final String granthName;
  final String pageNo;
  final String description;
  final String imageUrl;
  final String topic;

  Map<String, Object> toJson() => {
    'id': id,
    if (title.isNotEmpty) 'title': title,
    if (granthId.isNotEmpty) 'granth_id': granthId,
    if (granthName.isNotEmpty) 'granth_name': granthName,
    if (pageNo.isNotEmpty) 'page_no': pageNo,
    if (description.isNotEmpty) 'description': description,
    if (imageUrl.isNotEmpty) 'image_url': imageUrl,
    if (topic.isNotEmpty) 'topic': topic,
  };

  static VipCitation? fromJson(Object? j) {
    if (j is String) {
      final id = j.trim();
      return isVipPramanId(id) ? VipCitation(id: id) : null;
    }
    if (j is! Map) return null;
    final id = _s(j['id']).isNotEmpty ? _s(j['id']) : (_s(j['praman_id']).isNotEmpty ? _s(j['praman_id']) : _s(j['pramanId']));
    if (!isVipPramanId(id)) return null;
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = _s(j[k]);
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    return VipCitation(
      id: id,
      title: pick(['title', 'name']),
      granthId: pick(['granth_id', 'granthId']),
      granthName: pick(['granth_name', 'granth_title', 'granth']),
      pageNo: pick(['page_no', 'page', 'pageNo']),
      description: pick(['description', 'text', 'snippet']),
      imageUrl: pick(['image_url', 'imageUrl', 'image_path', 'image']),
      topic: pick(['topic', 'topic_title']),
    );
  }

  /// The citation as a [Praman] the normal pramaan card can draw.
  Praman toPraman() {
    final page = pageNo.isEmpty ? '' : 'पृष्ठ $pageNo';
    final desc = [description, page].where((e) => e.isNotEmpty).join('\n');
    return Praman({
      'id': id,
      'title': title,
      'description': desc,
      'granth_id': granthId,
      'granth_title': granthName,
      'image_path': vipMediaPath(imageUrl),
      'topic_title': topic,
      'topic_id': '',
      'vip': true,
      'page_no': pageNo,
    });
  }
}

List<VipCitation> vipCitationsFromJson(Object? v) => [
  if (v is List)
    for (final e in v) ?VipCitation.fromJson(e),
];

/// VIP pramaan citations in a Tatv AI answer. Looks in `cited`, `refs`, `citations`,
/// `cited_pramans`, `vip_citations` and `pramans` (objects with a `vip_p_*` id, or bare ids).
List<VipCitation> parseVipCitations(Map json) {
  final out = <VipCitation>[];
  final at = <String, int>{};
  void add(VipCitation? c) {
    if (c == null) return;
    final i = at[c.id];
    if (i == null) {
      at[c.id] = out.length;
      out.add(c);
    } else if (out[i].imageUrl.isEmpty && c.imageUrl.isNotEmpty) {
      out[i] = c; // a bare id first, the full object later
    }
  }

  for (final k in ['cited', 'refs', 'citations', 'cited_pramans', 'vip_citations', 'vip_cited', 'pramans']) {
    final list = json[k];
    if (list is! List) continue;
    for (final e in list.take(20)) {
      add(VipCitation.fromJson(e));
    }
  }
  return out;
}

/// Cited VIP pramaans remembered for this app run, so `#/pramans?id=vip_p_*` can show one that
/// is not in the user's catalog. Memory only.
class VipCitationStore {
  VipCitationStore._();
  static final VipCitationStore I = VipCitationStore._();
  final Map<String, Praman> _byId = {};

  void remember(Iterable<VipCitation> list) {
    for (final c in list) {
      final p = c.toPraman();
      final old = _byId[c.id];
      if (old != null && old.imagePath.isNotEmpty && p.imagePath.isEmpty) continue;
      _byId[c.id] = p;
    }
  }

  void rememberPraman(Praman p) {
    if (isVipPramanId(p.id)) _byId[p.id] = p;
  }

  Praman? lookup(String id) => _byId[id];

  void clear() => _byId.clear();
}

/// The pramaan to show for a VIP citation: the catalog copy when the user can browse it,
/// otherwise the citation's own details (image, title, granth, page, description).
Praman? resolveVipCitation(String id, {required Iterable<Praman> catalog, VipCitation? citation}) {
  for (final p in catalog) {
    if (p.id == id) return p;
  }
  if (citation != null && citation.id == id) {
    final p = citation.toPraman();
    if (p.imagePath.isNotEmpty || p.title.isNotEmpty) return p;
  }
  return VipCitationStore.I.lookup(id);
}
