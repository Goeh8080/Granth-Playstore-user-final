import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../config.dart' show kAdminBase, kAppKey;
import '../util/io.dart';
import 'firebase_bridge.dart';

/// A direct or broadcast message sent from the Admin panel (GUSER) to show on the main screen.
class AdminUserMessage {
  const AdminUserMessage({
    required this.id,
    required this.target,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.createdTs,
    required this.seen,
  });

  final int id;
  final String target;
  final String title;
  final String message;
  final String createdAt;
  final int createdTs;
  final bool seen;

  String get displayTitle => title.trim().isEmpty ? 'संदेश' : title.trim();

  static AdminUserMessage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final idRaw = raw['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw');
    if (id == null || id <= 0) return null;
    final msg = '${raw['message'] ?? ''}'.trim();
    if (msg.isEmpty) return null;
    final tsRaw = raw['created_ts'];
    final ts = tsRaw is int ? tsRaw : int.tryParse('$tsRaw') ?? 0;
    return AdminUserMessage(
      id: id,
      target: '${raw['target'] ?? 'user'}'.trim(),
      title: '${raw['title'] ?? ''}'.trim(),
      message: msg,
      createdAt: '${raw['created_at'] ?? ''}'.trim(),
      createdTs: ts,
      seen: raw['seen'] == true,
    );
  }
}

/// Fetches unread GUSER admin messages (`GET /user/messages?include_seen=0`) and acknowledges
/// them (`POST /user/messages/ack`). Fail-silent on 401/503/429/network errors.
class AdminMessagesService {
  AdminMessagesService({
    Dio? dio,
    String? base,
    FirebaseBridge? auth,
    Future<String?> Function()? tokenLoader,
    bool? enabled,
  }) : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 10))),
       base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
       _auth = auth ?? FirebaseBridge.I,
       _tokenLoader = tokenLoader,
       enabled = enabled ?? (!kIsWeb ? !Platform.environment.containsKey('FLUTTER_TEST') : true);

  static AdminMessagesService I = AdminMessagesService();

  final Dio _dio;
  final String base;
  final FirebaseBridge _auth;
  final Future<String?> Function()? _tokenLoader;
  bool enabled;

  final Set<int> _shownInSession = {};

  void resetForSignOut() {
    _shownInSession.clear();
  }

  Map<String, String> _headers(String token) => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
    if (kAppKey.isNotEmpty) 'X-App-Key': kAppKey.trim(),
  };

  Future<String?> _getToken() async {
    if (_tokenLoader != null) return _tokenLoader();
    if (!_auth.signedIn) return null;
    final idTok = await _auth.idToken();
    if (idTok != null && idTok.isNotEmpty) return idTok;
    return _auth.googleIdToken();
  }

  /// Returns unread active messages not yet shown in this session. Never throws.
  Future<List<AdminUserMessage>> fetchUnread({int limit = 20}) async {
    if (!enabled) return const [];
    final token = await _getToken();
    if (token == null || token.isEmpty) return const [];
    try {
      final res = await _dio.get<Object?>(
        '$base/user/messages',
        queryParameters: {'include_seen': 0, 'limit': limit.clamp(1, 50)},
        options: Options(headers: _headers(token), validateStatus: (s) => s != null && s < 600),
      );
      if (res.statusCode != 200 || res.data is! Map) return const [];
      final itemsRaw = (res.data as Map)['items'];
      if (itemsRaw is! List) return const [];
      final out = <AdminUserMessage>[];
      for (final item in itemsRaw) {
        final m = AdminUserMessage.fromJson(item);
        if (m != null && !m.seen && !_shownInSession.contains(m.id)) {
          out.add(m);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Marks message IDs as shown in this session and posts `POST /user/messages/ack`. Never throws.
  Future<bool> ack(List<int> ids) async {
    final clean = ids.where((id) => id > 0).toSet().take(50).toList();
    if (clean.isEmpty) return false;
    _shownInSession.addAll(clean);
    if (!enabled) return false;
    final token = await _getToken();
    if (token == null || token.isEmpty) return false;
    try {
      final res = await _dio.post<Object?>(
        '$base/user/messages/ack',
        data: {'ids': clean, 'id_token': token},
        options: Options(headers: _headers(token), validateStatus: (s) => s != null && s < 600),
      );
      return res.statusCode == 200 && res.data is Map && (res.data as Map)['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
