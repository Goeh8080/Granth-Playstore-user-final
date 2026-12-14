/// Round-3 (CONTRACT §19.1): live presence. `POST {kAdminBase}/presence/heartbeat` when the app
/// comes to the foreground, every 20 s while it stays there and on every screen change;
/// `POST /presence/leave` when it goes to the background. Nothing is sent in the background.
/// Fire-and-forget: any status or network error is ignored and never retried (the next tick is
/// the retry). The app key is sent as `X-App-Key` and never logged.
library;

import 'dart:async';
import 'dart:convert';
import '../util/io.dart' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../config.dart';
import '../state/router.dart';
import 'analytics.dart';
import 'firebase_bridge.dart';
import 'web_lifecycle.dart';

class Presence with WidgetsBindingObserver {
  Presence({Dio? dio, String? base, this.appKey = kAppKey, String Function()? iid, String? Function()? uid, String Function()? screen, Future<String?> Function(bool forceRefresh)? token, bool? enabled, bool? web, Future<int?> Function(String url, String body, Map<String, String> headers)? keepalive, bool Function(String url, String body)? beacon})
    : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 8))),
      base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
      _iid = iid ?? (() => Analytics.I.iid),
      _uid = uid ?? (() => FirebaseBridge.I.uid),
      _screen = screen ?? (() => Analytics.screenName(AppNav.I.route)),
      _token = token ?? ((force) => FirebaseBridge.I.googleIdToken(forceRefresh: force)),
      enabled = enabled ?? !Platform.environment.containsKey('FLUTTER_TEST'),
      _web = web ?? kIsWeb,
      _keepalive = keepalive ?? webKeepalivePost,
      _beacon = beacon ?? webBeacon;

  static Presence I = Presence();

  static const interval = Duration(seconds: 20);

  final Dio _dio;
  final String base;
  final String appKey;
  final String Function() _iid;
  final String? Function() _uid;
  final String Function() _screen;
  final bool enabled;
  final bool _web;
  final Future<int?> Function(String url, String body, Map<String, String> headers) _keepalive;
  final bool Function(String url, String body) _beacon;
  void Function()? _unhook;
  String? _lastToken; // web: the last ID token, so a page-closing "leave" needs no await
  final Future<String?> Function(bool forceRefresh) _token;
  bool _forceRefresh = false, _refreshAttempted = false, _signingOut = false;
  Future<void> _tail = Future<void>.value();
  bool _heartbeatPending = false;

  /// Drain prior heartbeats, then close the verified session before credentials vanish.
  Future<void> beforeSignOut() async {
    if (!enabled) return;
    _signingOut = true;
    await _tail;
    await _send('leave');
  }

  void afterSignOut() {
    _signingOut = false;
    if (_foreground) _beat();
  }

  bool _started = false;
  bool _foreground = false;
  Timer? _timer;
  String? _lastScreen;

  bool get foreground => _foreground;

  /// Called once after the first frame (the app is in the foreground then).
  void start() {
    if (_started) return; // web sends presence too (platform: web)
    _started = true;
    try {
      WidgetsBinding.instance.addObserver(this);
      AppNav.I.addListener(_onNav);
    } catch (_) {}
    if (_web) {
      // Browser tab: hidden → leave (the heartbeat timer stops), visible again → heartbeat; pagehide
      // (tab / window closing) → leave that still gets out. Flutter's own lifecycle is not relied on.
      _unhook ??= webLifecycleInstall(onVisibility: (visible) => visible ? _enterForeground() : _leave(), onPageHide: _leave);
    }
    _enterForeground();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _unhook?.call();
    _unhook = null;
    try {
      WidgetsBinding.instance.removeObserver(this);
      AppNav.I.removeListener(_onNav);
    } catch (_) {}
    _timer?.cancel();
    _timer = null;
    _foreground = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _enterForeground();
      case AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached:
        _leave();
      case AppLifecycleState.inactive:
        break; // a dialog / the notification shade: still on screen
    }
  }

  void _enterForeground() {
    if (_foreground) return;
    _foreground = true;
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => _beat());
    _beat();
  }

  void _leave() {
    if (!_foreground) return;
    _foreground = false;
    _timer?.cancel();
    _timer = null;
    if (_web) {
      _leaveWeb();
    } else {
      unawaited(_post('leave'));
    }
  }

  /// Web: sent at once (no awaits) as a keep-alive fetch with the same headers as a heartbeat, so it
  /// survives the page closing; if the browser has no keep-alive fetch, `sendBeacon` carries
  /// `app_key` (and the token) in the body, because a beacon cannot set headers.
  void _leaveWeb() {
    if (!enabled || _signingOut) return;
    try {
      final b = body();
      if (b == null) return;
      final tok = _lastToken;
      if (tok != null && tok.isNotEmpty) b['id_token'] = tok;
      if (utf8.encode(jsonEncode(b)).length > 6144) b.remove('id_token');
      final url = '$base/presence/leave';
      final key = appKey.trim();
      unawaited(
        _keepalive(url, jsonEncode(b), {'Content-Type': 'application/json', if (key.isNotEmpty) 'X-App-Key': key}).then((status) {
          if (status == null) {
            if (key.isNotEmpty) b['app_key'] = key;
            _beacon(url, jsonEncode(b));
          }
        }).catchError((Object _) {}),
      );
    } catch (_) {}
  }

  /// Test hook: what a closing page does.
  @visibleForTesting
  void debugLeave() => _leave();

  void _onNav() {
    if (!_foreground) return;
    if (_safeScreen() == _lastScreen) return;
    _beat();
  }

  void _beat() {
    if (_foreground) unawaited(_post('heartbeat'));
  }

  String? _safeScreen() {
    try {
      final s = _screen().toLowerCase();
      return RegExp(r'^[a-z0-9_-]{1,24}$').hasMatch(s) ? s : null;
    } catch (_) {
      return null;
    }
  }

  /// The JSON body (CONTRACT §19.1). Invalid optional fields are left out.
  @visibleForTesting
  Map<String, String>? body() {
    final iid = _iid();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(iid)) return null;
    String? uid;
    try {
      uid = _uid();
    } catch (_) {}
    final scr = _safeScreen();
    return {
      'install_id': iid,
      if (uid != null && RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(uid)) 'uid': uid,
      'screen': ?scr,
      'platform': _web ? 'web' : 'android',
      if (RegExp(r'^[0-9A-Za-z.+_-]{1,24}$').hasMatch(kAppVersion)) 'app_version': kAppVersion,
    };
  }

  Future<void> _post(String kind) {
    if (!enabled || _signingOut || (kind == 'heartbeat' && _heartbeatPending)) return Future<void>.value();
    if (kind == 'heartbeat') _heartbeatPending = true;
    final next = _tail.then((_) => _send(kind)).whenComplete(() {
      if (kind == 'heartbeat') _heartbeatPending = false;
    });
    _tail = next;
    return next;
  }

  Future<void> _send(String kind) async {
    if (!enabled) return;
    try {
      final b = body();
      if (b == null) return;
      final force = _forceRefresh;
      _forceRefresh = false;
      final token = await _token(force).timeout(const Duration(seconds: 5));
      _lastToken = token;
      if (token != null && token.isNotEmpty) b['id_token'] = token;
      if (utf8.encode(jsonEncode(b)).length > 6144) b.remove('id_token');
      if (kind == 'heartbeat') _lastScreen = b['screen'];
      final response = await _dio.post<String>(
        '$base/presence/$kind',
        data: jsonEncode(b),
        options: Options(
          contentType: 'application/json',
          headers: {if (appKey.trim().isNotEmpty) 'X-App-Key': appKey.trim()},
          responseType: ResponseType.plain,
          validateStatus: (_) => true, // 204 ok; 4xx/5xx ignored, no retry
        ),
      );
      final identity = response.headers.value('x-granth-identity');
      if (identity == 'verified' || identity == 'none') _refreshAttempted = false;
      if ((identity == 'expired' || identity == 'invalid') && !_refreshAttempted) {
        _refreshAttempted = true;
        _forceRefresh = true; // next tick only; no immediate retry or refresh loop
      }
    } catch (_) {
      // Offline / timeout: skip; the next heartbeat tick tries again.
    }
  }
}
