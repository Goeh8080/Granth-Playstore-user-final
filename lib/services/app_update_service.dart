import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart' show kAdminBase, kAppKey;
import '../util/io.dart';

/// Public app update configuration served by `GET /app-update`.
class AppUpdateConfig {
  const AppUpdateConfig({
    required this.enabled,
    required this.active,
    this.id,
    this.title,
    this.latestVersion,
    this.message,
    this.linkType,
    this.apkUrl,
    this.playUrl,
    this.downloadUrl,
    this.reshow = false,
    this.updatedAt,
  });

  final bool enabled;
  final bool active;
  final String? id;
  final String? title;
  final String? latestVersion;
  final String? message;
  final String? linkType;
  final String? apkUrl;
  final String? playUrl;
  final String? downloadUrl;
  final bool reshow;
  final String? updatedAt;

  bool get hasActionableUrl {
    final u = (downloadUrl ?? '').trim();
    return u.startsWith('https://') || u.startsWith('http://');
  }

  bool get isLive => enabled && active && hasActionableUrl;

  String get effectiveId => (id != null && id!.trim().isNotEmpty) ? id!.trim() : (updatedAt ?? latestVersion ?? downloadUrl ?? '').trim();

  String get displayTitle => (title != null && title!.trim().isNotEmpty) ? title!.trim() : 'नया अपडेट उपलब्ध है';

  String get displayMessage => (message != null && message!.trim().isNotEmpty) ? message!.trim() : 'बेहतर अनुभव के लिए ऐप का नया वर्शन अपडेट करें।';

  static String? _str(Object? v) {
    if (v == null) return null;
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  static AppUpdateConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return AppUpdateConfig(
      enabled: raw['enabled'] == true,
      active: raw['active'] == true,
      id: _str(raw['id']),
      title: _str(raw['title']),
      latestVersion: _str(raw['latestVersion']),
      message: _str(raw['message']),
      linkType: _str(raw['linkType']),
      apkUrl: _str(raw['apkUrl']),
      playUrl: _str(raw['playUrl']),
      downloadUrl: _str(raw['downloadUrl']),
      reshow: raw['reshow'] == true,
      updatedAt: _str(raw['updatedAt']),
    );
  }
}

/// Checks `GET /app-update` and tracks dismissed update IDs across sessions (respecting `reshow`)
/// and within the current session. Fail-silent on network/API errors.
class AppUpdateService {
  AppUpdateService({
    Dio? dio,
    String? base,
    Future<SharedPreferences> Function()? prefsLoader,
    bool? enabled,
  }) : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 10))),
       base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
       _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
       enabled = enabled ?? (!kIsWeb ? !Platform.environment.containsKey('FLUTTER_TEST') : true);

  static AppUpdateService I = AppUpdateService();

  static const String kDismissedIdKey = 'granth-app-update-dismissed-id';

  final Dio _dio;
  final String base;
  final Future<SharedPreferences> Function() _prefsLoader;
  bool enabled;

  final Set<String> _dismissedInSession = {};

  /// Fetches the live update config if it should be shown to the user right now; otherwise null.
  Future<AppUpdateConfig?> checkForUpdate() async {
    if (!enabled) return null;
    try {
      final res = await _dio.get<Object?>(
        '$base/app-update',
        options: Options(
          headers: {
            'Cache-Control': 'no-store',
            if (kAppKey.isNotEmpty) 'X-App-Key': kAppKey.trim(),
          },
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      if (res.statusCode != 200) return null;
      final cfg = AppUpdateConfig.fromJson(res.data);
      if (cfg == null || !cfg.isLive) return null;
      final key = cfg.effectiveId;
      if (_dismissedInSession.contains(key)) return null;
      if (!cfg.reshow) {
        try {
          final prefs = await _prefsLoader();
          if (prefs.getString(kDismissedIdKey) == key) return null;
        } catch (_) {}
      }
      return cfg;
    } catch (_) {
      return null;
    }
  }

  /// Records dismissal: always prevents re-showing in the current session, and persists to
  /// SharedPreferences when `!config.reshow`.
  Future<void> markDismissed(AppUpdateConfig config) async {
    final key = config.effectiveId;
    if (key.isEmpty) return;
    _dismissedInSession.add(key);
    if (!config.reshow) {
      try {
        final prefs = await _prefsLoader();
        await prefs.setString(kDismissedIdKey, key);
      } catch (_) {}
    }
  }
}
