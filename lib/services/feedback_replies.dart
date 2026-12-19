import 'dart:async';
import 'dart:convert';
import '../util/io.dart';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config.dart' show kAdminBase, kAppKey;
import '../state/toast.dart';
import 'firebase_bridge.dart';
import 'native_bridge.dart';
import 'storage.dart';

const kFeedbackReplyNoticeTitle = 'फ़ीडबैक का जवाब आया है';

/// A user's submitted feedback row + optional admin reply (`GET /feedback/my`).
class FeedbackReplyItem {
  const FeedbackReplyItem({
    required this.id,
    required this.message,
    required this.rating,
    required this.createdAt,
    required this.adminReply,
    required this.repliedAt,
    required this.repliedTs,
    required this.seen,
  });

  final int id;
  final String message;
  final int rating;
  final String createdAt;
  final String adminReply;
  final String repliedAt;
  final int repliedTs;
  final bool seen;

  bool get hasReply => adminReply.trim().isNotEmpty;

  static FeedbackReplyItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'] is int ? raw['id'] as int : int.tryParse('${raw['id'] ?? ''}');
    if (id == null) return null;
    final rating = raw['rating'] is int ? raw['rating'] as int : int.tryParse('${raw['rating'] ?? ''}') ?? 0;
    final repliedTs = raw['replied_ts'] is int ? raw['replied_ts'] as int : int.tryParse('${raw['replied_ts'] ?? ''}') ?? 0;
    final seenRaw = raw['seen'];
    final seen = seenRaw == true || seenRaw == 1 || seenRaw == '1';
    return FeedbackReplyItem(
      id: id,
      message: '${raw['message'] ?? ''}'.trim(),
      rating: rating,
      createdAt: '${raw['created_at'] ?? ''}'.trim(),
      adminReply: '${raw['admin_reply'] ?? ''}'.trim(),
      repliedAt: '${raw['replied_at'] ?? ''}'.trim(),
      repliedTs: repliedTs,
      seen: seen,
    );
  }
}

/// Polls `GET /feedback/my` (mirroring AI-3 `/ai/my-questions`) and sends local notifications
/// + in-app toast when the admin replies to a user's feedback. Also loads full history for the
/// Feedback screen and acknowledges seen replies via `POST /feedback/my/ack`.
class FeedbackReplyService extends ChangeNotifier {
  FeedbackReplyService({
    Dio? dio,
    String? base,
    FirebaseBridge? auth,
    bool? enabled,
    Future<String?> Function()? tokenLoader,
    Future<void> Function(int count, String text)? notify,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               sendTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
               responseType: ResponseType.plain,
               validateStatus: (s) => s != null && s < 600,
             ),
           ),
       base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
       _auth = auth ?? FirebaseBridge.I,
       _tokenLoader = tokenLoader,
       _notify = notify,
       enabled = enabled ?? (!kIsWeb ? !Platform.environment.containsKey('FLUTTER_TEST') : true);

  static FeedbackReplyService I = FeedbackReplyService();

  static const kSinceKey = 'feedback-reply-since';
  static const kNotifiedKey = 'feedback-reply-notified';

  final Dio _dio;
  final String base;
  final FirebaseBridge _auth;
  final Future<String?> Function()? _tokenLoader;
  final Future<void> Function(int count, String text)? _notify;
  bool enabled;

  List<FeedbackReplyItem> history = const [];
  int unreadReplies = 0;
  bool loading = false;
  bool _polling = false;
  DateTime? _lastPoll;

  Map<String, String> _headers(String tok) => {
    'Authorization': 'Bearer $tok',
    'Content-Type': 'application/json',
    if (kAppKey.isNotEmpty) 'X-App-Key': kAppKey.trim(),
  };

  Future<String?> _getToken() async {
    if (_tokenLoader != null) return _tokenLoader();
    final g = await _auth.googleIdToken();
    if (g != null && g.isNotEmpty) return g;
    return _auth.idToken();
  }

  Set<int> _notifiedSet() {
    try {
      final raw = Store.I.getString(kNotifiedKey);
      if (raw == null || raw.isEmpty) return <int>{};
      final list = jsonDecode(raw);
      if (list is List) {
        return {
          for (final e in list)
            if (e is int) e else if (int.tryParse('$e') != null) int.parse('$e'),
        };
      }
    } catch (_) {}
    return <int>{};
  }

  Future<void> _saveNotified(Set<int> ids) async {
    final trimmed = ids.toList()..sort();
    final keep = trimmed.length > 200 ? trimmed.sublist(trimmed.length - 200) : trimmed;
    await Store.I.setString(kNotifiedKey, jsonEncode(keep));
  }

  /// Background poll for unread admin replies (`include_seen=0`).
  /// Fires local notification + toast for newly replied items.
  Future<int> poll({bool force = false}) async {
    if (!enabled || _polling) return 0;
    if (!_auth.signedIn && _tokenLoader == null) return 0;
    final now = DateTime.now();
    if (!force && _lastPoll != null && now.difference(_lastPoll!) < const Duration(seconds: 45)) {
      return 0;
    }
    _polling = true;
    _lastPoll = now;
    var newlyNotified = 0;
    String? firstReply;

    try {
      final tok = await _getToken();
      if (tok == null || tok.isEmpty) return 0;

      final since = Store.I.getString(kSinceKey);
      final qp = <String, dynamic>{
        'include_seen': 0,
        'limit': 20,
        if (since != null && since.isNotEmpty && since != '0') 'since': since,
      };
      final res = await _dio.get<String>(
        '$base/feedback/my',
        queryParameters: qp,
        options: Options(headers: _headers(tok)),
      );
      if ((res.statusCode ?? 0) != 200) return 0;
      final j = _decode(res.data);
      if (j is! Map) return 0;

      final rawItems = j['items'];
      final items = <FeedbackReplyItem>[];
      if (rawItems is List) {
        for (final e in rawItems) {
          final item = FeedbackReplyItem.fromJson(e);
          if (item != null) items.add(item);
        }
      }

      final unreadRaw = j['unread_replies'];
      unreadReplies = unreadRaw is int ? unreadRaw : items.where((i) => i.hasReply && !i.seen).length;

      final notified = _notifiedSet();
      for (final item in items) {
        if (item.hasReply && !item.seen && !notified.contains(item.id)) {
          notified.add(item.id);
          newlyNotified++;
          firstReply ??= item.adminReply;
        }
      }
      if (newlyNotified > 0) {
        await _saveNotified(notified);
      }

      final nextSince = j['next_since'];
      if (nextSince != null) {
        await Store.I.setString(kSinceKey, '$nextSince');
      }
      notifyListeners();
    } catch (_) {
      // Offline / pending deploy: silent no-op.
    } finally {
      _polling = false;
    }

    if (newlyNotified > 0) {
      try {
        await (_notify ?? _defaultNotify)(newlyNotified, firstReply ?? '');
      } catch (_) {}
    }
    return newlyNotified;
  }

  /// Loads full feedback + reply history (`include_seen=1`) for the Feedback screen,
  /// and acknowledges any unseen replied items via `POST /feedback/my/ack`.
  Future<void> loadHistory({int limit = 20, bool autoAck = true}) async {
    if (!enabled) return;
    if (!_auth.signedIn && _tokenLoader == null) {
      history = const [];
      unreadReplies = 0;
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    try {
      final tok = await _getToken();
      if (tok == null || tok.isEmpty) return;
      final res = await _dio.get<String>(
        '$base/feedback/my',
        queryParameters: {'include_seen': 1, 'limit': limit},
        options: Options(headers: _headers(tok)),
      );
      if ((res.statusCode ?? 0) != 200) return;
      final j = _decode(res.data);
      if (j is! Map) return;
      final rawItems = j['items'];
      final list = <FeedbackReplyItem>[];
      if (rawItems is List) {
        for (final e in rawItems) {
          final item = FeedbackReplyItem.fromJson(e);
          if (item != null) list.add(item);
        }
      }
      history = list;
      final unreadIds = list.where((i) => i.hasReply && !i.seen).map((i) => i.id).toList();
      final unreadRaw = j['unread_replies'];
      unreadReplies = unreadRaw is int ? unreadRaw : unreadIds.length;
      if (autoAck && unreadIds.isNotEmpty) {
        await ack(unreadIds);
      }
    } catch (_) {
      // Keep existing history if offline.
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Marks replied feedback items as seen (`POST /feedback/my/ack`).
  Future<bool> ack(List<int> ids) async {
    if (ids.isEmpty) return true;
    try {
      final tok = await _getToken();
      if (tok == null || tok.isEmpty) return false;
      final res = await _dio.post<String>(
        '$base/feedback/my/ack',
        data: jsonEncode({'ids': ids.take(50).toList()}),
        options: Options(headers: _headers(tok)),
      );
      if ((res.statusCode ?? 0) == 200) {
        final ackedSet = ids.toSet();
        history = history
            .map((i) => ackedSet.contains(i.id)
                ? FeedbackReplyItem(
                    id: i.id,
                    message: i.message,
                    rating: i.rating,
                    createdAt: i.createdAt,
                    adminReply: i.adminReply,
                    repliedAt: i.repliedAt,
                    repliedTs: i.repliedTs,
                    seen: true,
                  )
                : i)
            .toList();
        unreadReplies = history.where((i) => i.hasReply && !i.seen).length;
        notifyListeners();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _defaultNotify(int count, String text) async {
    final one = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final body = count > 1
        ? 'आपके फ़ीडबैक पर $count नए जवाब आए हैं'
        : (one.length > 90 ? '${one.substring(0, 89)}…' : (one.isEmpty ? 'आपके फ़ीडबैक का जवाब आया है' : one));
    Toast.show('$kFeedbackReplyNoticeTitle · $body');
    if (!kIsWeb) {
      await NativeBridge.pdfNotice('answerNotice', {'title': kFeedbackReplyNoticeTitle, 'text': body});
    }
  }

  Object? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }
}
