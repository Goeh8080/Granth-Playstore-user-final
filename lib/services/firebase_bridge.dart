/// Firebase (project granth-management): Analytics, Crashlytics, optional Google sign-in and
/// FCM topic subscriptions. Everything is optional and guarded: when Firebase can not start
/// (tests, no Play services, offline first run) the app works exactly as before.
library;

import 'dart:async';
import 'dart:convert';
import '../util/io.dart';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';

import 'windows_google_sign_in.dart';

import '../state/router.dart';
import '../state/toast.dart';
import 'analytics.dart';
import 'native_bridge.dart';
import 'remote_config.dart';
import 'presence.dart';
import 'storage.dart';
import 'support.dart';
import 'local_data_wipe.dart';
import '../util/log.dart';

/// Optional Web OAuth client id (when google-services.json carries none).
const String kGoogleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID', defaultValue: '386256348529-55gsprsn906i00e6726tu1gdo253kipv.apps.googleusercontent.com');

/// Wall-clock cap for a Google sign-in attempt (picker + Firebase). After this the
/// attempt is cancelled, partial Google/Firebase state is cleared, and the user can retry.
/// Dec 13: was 10 s — that also counted the time the user spends in the Google account picker
/// (plus a cold Play-services / Credential Manager start), so a normal first sign-in was cut off
/// with "Sign-in failed" while the second (warm) one worked. Human picker time is now allowed.
const Duration kSignInTimeout = Duration(seconds: 90);
const String kSignInFailed = 'Sign-in failed, try again';

/// Web build only: the Firebase web app config, injected at build time with --dart-define
/// (GitHub Actions secrets). Android reads google-services.json instead; nothing is committed.
const String kFbApiKey = String.fromEnvironment('FIREBASE_API_KEY');
const String kFbAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
const String kFbProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'granth-management');
const String kFbStorageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
const String kFbSenderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
const String kFbAppId = String.fromEnvironment('FIREBASE_APP_ID');

/// Public Firebase web config (already shipped in the web build). Used by the Windows build,
/// which is compiled without the --dart-define values.
const String kPublicFbApiKey = 'AIzaSyDXaIYuN2n6ExVja8gOW77aluILj4RGhYc';
const String kPublicFbWebAppId = '1:386256348529:web:7a3c4a9096a247105402d0';

/// FCM topics (provisional until CONTRACT.md names them; see round14_backend_needs.md).
/// CONTRACT §6.3 FCM topics. `all` is always on (unless `flags.notifications_enabled` is false).
class PushTopics {
  static const all = 'all';
  static const newPraman = 'new_praman';
  static const newTopic = 'new_topic';
  static const trending = 'trending';
  static const daily = 'daily';
  static const toggles = [daily, newPraman, newTopic, trending];
  static const every = [all, ...toggles];
}

class AccountInfo {
  const AccountInfo({required this.email, this.name = '', this.photo = ''});
  final String email, name, photo;
  Map<String, String> toJson() => {'email': email, 'name': name, 'photo': photo};
  static AccountInfo? fromJson(Object? j) =>
      j is Map && j['email'] is String && (j['email'] as String).isNotEmpty ? AccountInfo(email: j['email'] as String, name: '${j['name'] ?? ''}', photo: '${j['photo'] ?? ''}') : null;
}

class FirebaseBridge extends ChangeNotifier {
  FirebaseBridge._();
  static final FirebaseBridge I = FirebaseBridge._();

  static const kAccount = 'granth-account';
  static const kPush = 'granth-push-topics';

  bool ready = false;
  bool busy = false;
  String? error;

  /// Round-2: what the sign-in is doing right now (shown under the button), e.g. "Google खाता…".
  String? stage;
  AccountInfo? _account;

  static bool get _supported => !kIsWeb && Platform.isAndroid && !Platform.environment.containsKey('FLUTTER_TEST');

  /// Dec 19: Windows desktop build — Google sign-in via the browser helper + loopback.
  static bool get _windows => !kIsWeb && Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST');

  AccountInfo? get account => _account ??= AccountInfo.fromJson(_decode(Store.I.getString(kAccount)));
  bool get signedIn => account != null;

  /// The Firebase uid while signed in (for presence); null when signed out or Firebase is off.
  String? get uid {
    if (!signedIn || !ready) return null;
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static Object? _decode(String? s) {
    try {
      return s == null ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  Future<void>? _initRun;

  /// Tests: stands in for the real start-up in [init].
  @visibleForTesting
  Future<void> Function()? debugInit;

  /// One shared start-up: every caller (main, the sign-in button) waits for the same run; a
  /// failed run is tried again on the next call.
  /// Login gate: true once start-up has checked the cached account against Firebase Auth
  /// (or given up), and true once a start-up run has begun. Until then a cached "signed in"
  /// may still turn into "signed out", so the gate does not mount HomeShell on it.
  bool authSettled = false;
  bool authInitStarted = false;

  void _settleAuth() {
    if (authSettled) return;
    authSettled = true;
    notifyListeners();
  }

  Future<void> init() {
    authInitStarted = true;
    if (ready) return Future<void>.value();
    return _initRun ??= (debugInit != null ? debugInit!() : _initOnce()).whenComplete(() {
      if (!ready) _initRun = null;
      // Web restores the Firebase user asynchronously (see _initWeb); it settles there.
      if (!kIsWeb || !ready) _settleAuth();
    });
  }

  @visibleForTesting
  void debugResetInit() => _initRun = null;

  Future<void> _initOnce() async {
    if (kIsWeb) return _initWeb();
    if (_windows) return _initWindows();
    if (!_supported || ready) return;
    try {
      await Firebase.initializeApp().timeout(const Duration(seconds: 8));
      ready = true;
      // Dec 13: GoogleSignIn.initialize() is warmed up now, not on the first tap.
      unawaited(_gReady().catchError((Object _) {}));
    } catch (e) {
      log('firebase: init: $e');
      return;
    }
    try {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
      final prev = FlutterError.onError;
      FlutterError.onError = (d) {
        prev?.call(d);
        FirebaseCrashlytics.instance.recordFlutterError(d);
      };
      final prevP = PlatformDispatcher.instance.onError;
      PlatformDispatcher.instance.onError = (e, st) {
        FirebaseCrashlytics.instance.recordError(e, st, fatal: true);
        return prevP?.call(e, st) ?? true;
      };
    } catch (e) {
      log('firebase: crashlytics: $e');
    }
    Analytics.screenForward = (screen) => unawaited(FirebaseAnalytics.instance.logScreenView(screenName: screen).catchError((_) {}));
    Analytics.forward = (name, params) => unawaited(FirebaseAnalytics.instance.logEvent(name: name, parameters: params).catchError((_) {}));
    Analytics.userIdForward = (uid) => unawaited(FirebaseAnalytics.instance.setUserId(id: uid).catchError((_) {}));
    Analytics.userPropertyForward = (name, value) => unawaited(FirebaseAnalytics.instance.setUserProperty(name: name, value: value).catchError((_) {}));
    Analytics.resetForward = () => unawaited(FirebaseAnalytics.instance.resetAnalyticsData().catchError((_) {}));
    Analytics.appInstanceIdLoader = () => FirebaseAnalytics.instance.appInstanceId;
    Analytics.deviceKeyLoader = NativeBridge.hashedDeviceKey;
    unawaited(() async {
      try {
        Analytics.applyDeviceKey(await NativeBridge.hashedDeviceKey());
      } catch (_) {}
    }());
    // The signed-in Firebase user wins over the cache (e.g. revoked on another device).
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null && _account != null) await _setAccount(null);
      if (u != null && u.email != null) await _setAccount(AccountInfo(email: u.email!, name: u.displayName ?? '', photo: u.photoURL ?? ''));
      Analytics.applyUser(u?.uid);
    } catch (_) {}
    unawaited(syncTopics());
    unawaited(_initMessaging());
    notifyListeners();
  }

  /// Records a non-fatal error (no-op without Firebase).
  void recordError(Object e, StackTrace? st) {
    if (kIsWeb || !ready) return; // no crash reporting on web
    try {
      FirebaseCrashlytics.instance.recordError(e, st);
    } catch (_) {}
  }

  Future<void> _setAccount(AccountInfo? a) async {
    _account = a;
    if (a == null) {
      await Store.I.remove(kAccount);
      Analytics.applyUser(null);
    } else {
      await Store.I.setString(kAccount, jsonEncode(a.toJson()));
      Analytics.applyUser(uid);
    }
    notifyListeners();
  }

  /// Google sign-in (optional). Returns null on success, or a Hindi message.
  Future<void>? _gInit;

  /// Tests: stands in for the Google account picker + Firebase credential sign-in.
  @visibleForTesting
  Future<AccountInfo> Function()? debugAuthenticate;

  /// Tests: stands in for each real Google/Firebase step of [signIn] ('authenticate' → id token,
  /// 'credential' / 'provider' → AccountInfo, 'signOut', 'disconnect'); calls go to [debugGoogleCalls].
  @visibleForTesting
  Future<Object?> Function(String step)? debugGoogleStep;
  @visibleForTesting
  final List<String> debugGoogleCalls = [];

  /// Tests: stand-ins for FirebaseAuth.signOut / GoogleSignIn.signOut / disconnect; each call
  /// is recorded in [debugSignOutCalls].
  @visibleForTesting
  Future<void> Function(String step)? debugSignOutStep;
  @visibleForTesting
  final List<String> debugSignOutCalls = [];

  Future<void> _gReady() => _gInit ??= GoogleSignIn.instance.initialize(serverClientId: kGoogleWebClientId.isEmpty ? null : kGoogleWebClientId).timeout(const Duration(seconds: 8)).catchError((Object e) {
    _gInit = null;
    throw e;
  });

  /// Tests may shorten the 10 s cap (the timeout test); always reset in tearDown.
  @visibleForTesting
  Duration signInTimeout = kSignInTimeout;

  /// Bumped by [signOut]/[deleteAccount]: a sign-in that finishes after them is ignored.
  int _gen = 0;

  Future<String?> signIn() async {
    if (kIsWeb) return _signInWeb();
    if (_windows || debugWindowsSignIn != null) return _signInWindows();
    if (busy) return null;
    final gen = ++_gen;
    final hadAccount = signedIn;
    busy = true;
    error = null;
    _stage('Google से जुड़ रहे हैं…');
    debugGoogleCalls.clear();
    try {
      return await _signInBody(gen, hadAccount).timeout(signInTimeout);
    } on TimeoutException {
      log('sign-in: timed out after ${signInTimeout.inSeconds}s');
      await _abortSignIn(gen, hadAccount);
      return error = kSignInFailed;
    } finally {
      busy = false;
      stage = null;
      notifyListeners();
    }
  }

  Future<String?> _signInBody(int gen, bool hadAccount) async {
    if (debugAuthenticate != null) {
      try {
        final a = await debugAuthenticate!();
        if (gen != _gen) return null; // logged out / timed out meanwhile
        await _setAccount(a);
        if (gen != _gen) {
          if (!hadAccount) await _setAccount(null);
          return null;
        }
        return null;
      } catch (e) {
        await _abortSignIn(gen, hadAccount);
        return error = kSignInFailed;
      }
    }
    final fake = debugGoogleStep;
    // Dec 13 root cause: Firebase starts unawaited at launch; a tap before it was up got
    // "Firebase चालू नहीं" (first try fails, second works). The sign-in now waits for it.
    if (!ready && (fake == null || debugInit != null)) {
      _stage('लॉगिन तैयार हो रहा है…');
      try {
        await init().timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    if (fake == null && !ready) {
      log('sign-in: firebase not ready (google-services.json missing from build?)');
      return error = 'लॉगिन अभी उपलब्ध नहीं है (Firebase चालू नहीं)।';
    }
    Future<T> step<T>(String name, Future<T> Function() real) async {
      debugGoogleCalls.add(name);
      return fake != null ? (await fake(name)) as T : real();
    }

    // Picker → id token → Firebase credential sign-in (also creates the user on first sign-in).
    Future<AccountInfo> viaPicker() async {
      final idToken = await step<String?>('authenticate', () async {
        final g = GoogleSignIn.instance;
        // google_sign_in 7.x: initialize() must be called exactly once per app run.
        await _gReady();
        if (!g.supportsAuthenticate()) throw StateError('authenticate-unsupported');
        _stage('Google खाता चुनें…');
        final acc = await g.authenticate();
        _stage('खाता मिला, लॉगिन हो रहा है…');
        return acc.authentication.idToken;
      });
      if (idToken == null || idToken.isEmpty) throw StateError('no-id-token');
      return step<AccountInfo>('credential', () async {
        final cred = await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken)).timeout(const Duration(seconds: 8));
        final u = cred.user;
        if (u == null) throw StateError('no-firebase-user');
        return AccountInfo(email: u.email ?? '', name: u.displayName ?? '', photo: u.photoURL ?? '');
      });
    }

    String code(GoogleSignInException e) {
      final d = (e.description ?? '').trim();
      return '${e.code.name}${d.isEmpty ? '' : ': $d'}';
    }

    try {
      AccountInfo a;
      try {
        a = await viaPicker();
      } on GoogleSignInException catch (e) {
        final first = code(e);
        log('google sign-in failed: $first');
        recordError(e, StackTrace.current);
        // "canceled" / "[16] Account reauth failed": a stale cached Google account. Clear it, retry once.
        final stale = e.code == GoogleSignInExceptionCode.canceled || first.contains('[16]') || first.toLowerCase().contains('reauth');
        if (!stale) {
          await _abortSignIn(gen, false);
          return error = 'Google लॉगिन नहीं हो सका ($first)। कृपया इंटरनेट जाँचें और दोबारा प्रयास करें।';
        }
        for (final n in ['signOut', 'disconnect']) {
          try {
            await step<void>(n, () async => n == 'signOut' ? GoogleSignIn.instance.signOut() : GoogleSignIn.instance.disconnect());
          } catch (x) {
            log('sign-in retry: $n: $x');
          }
        }
        _stage('दोबारा कोशिश हो रही है…');
        try {
          a = await viaPicker();
        } on GoogleSignInException catch (e2) {
          final second = code(e2);
          log('google sign-in retry failed: $second; trying Firebase provider sign-in');
          _stage('दूसरे तरीके से लॉगिन हो रहा है…');
          try {
            a = await step<AccountInfo>('provider', () async {
              final cred = await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider()).timeout(const Duration(seconds: 8));
              final u = cred.user;
              if (u == null) throw StateError('no-firebase-user');
              return AccountInfo(email: u.email ?? '', name: u.displayName ?? '', photo: u.photoURL ?? '');
            });
          } on FirebaseAuthException catch (e3) {
            await _abortSignIn(gen, false);
            return error = 'Google लॉगिन नहीं हो सका ($first → $second → provider: ${e3.code})। दोबारा प्रयास करें।';
          } catch (e3) {
            await _abortSignIn(gen, false);
            return error = 'Google लॉगिन नहीं हो सका ($first → $second → provider: $e3)। दोबारा प्रयास करें।';
          }
        }
      }
      if (gen != _gen) {
        // Logged out / timed out while the picker / token exchange was running: don't log back in.
        if (fake == null) unawaited(FirebaseAuth.instance.signOut().catchError((Object _) {}));
        return null;
      }
      // Persist and notify so LoginGate can leave the sign-in page immediately.
      // Nothing else is awaited here (presence, FCM, analytics already run in the background).
      await _setAccount(a);
      if (gen != _gen) {
        // Timed out or signed out in the gap after persist.
        if (!hadAccount) await _setAccount(null);
        if (fake == null) unawaited(FirebaseAuth.instance.signOut().catchError((Object _) {}));
        return null;
      }
      return null;
    } on FirebaseAuthException catch (e) {
      log('firebase auth sign-in failed: code=${e.code} msg=${e.message}');
      recordError(e, StackTrace.current);
      await _abortSignIn(gen, false);
      return error = 'लॉगिन नहीं हो सका (${e.code})। कृपया दोबारा प्रयास करें।';
    } catch (e) {
      if (e is TimeoutException) rethrow; // outer signIn() cap
      log('sign-in failed: $e');
      recordError(e, StackTrace.current);
      await _abortSignIn(gen, false);
      return error = 'Google लॉगिन नहीं हो सका ($e)।';
    }
  }

  /// Drop a half-finished attempt so the login button can be used again.
  Future<void> _abortSignIn(int gen, bool hadAccount) async {
    if (gen == _gen) _gen++;
    if (!hadAccount && signedIn) {
      try {
        await _setAccount(null);
      } catch (_) {}
    }
    if (debugGoogleStep != null || debugAuthenticate != null) return;
    Future<void> quietly(Future<void> Function() fn) async {
      try {
        await fn().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    if (ready) await quietly(() => FirebaseAuth.instance.signOut());
    await quietly(() async {
      await _gReady();
      await GoogleSignIn.instance.signOut();
    });
    await quietly(() async {
      await _gReady();
      await GoogleSignIn.instance.disconnect();
    });
  }

  /// Logout: Firebase and Google are both signed out (each step on its own, so one failure
  /// never skips the other). If Google's signOut fails, disconnect clears the cached account so
  /// the next "Sign in with Google" shows the account picker again (another account works too).
  /// The local account is cleared and the login gate shows again.
  void _stage(String s) {
    stage = s;
    notifyListeners();
  }

  Future<void> signOut() async {
    if (kIsWeb) return _signOutWeb();
    if (_windows) {
      _gen++;
      try {
        if (ready) await FirebaseAuth.instance.signOut();
      } catch (e) {
        log('sign-out: $e');
      }
      busy = false;
      error = null;
      stage = null;
      await Store.I.remove(Store.kLoginSeen);
      await _setAccount(null);
      return;
    }
    _gen++; // an in-flight sign-in result is dropped
    await Presence.I.beforeSignOut();
    Future<bool> step(String name, Future<void> Function() real) async {
      debugSignOutCalls.add(name);
      try {
        await (debugSignOutStep != null ? debugSignOutStep!(name) : real());
        return true;
      } catch (e) {
        log('sign-out: $name: $e');
        return false;
      }
    }

    if (ready || debugSignOutStep != null) {
      await step('firebase', () => FirebaseAuth.instance.signOut());
      final ok = await step('google', () async {
        await _gReady();
        await GoogleSignIn.instance.signOut();
      });
      if (!ok) {
        await step('disconnect', () async {
          await _gReady();
          await GoogleSignIn.instance.disconnect();
        });
      }
    }
    busy = false;
    error = null;
    stage = null;
    await Store.I.remove(Store.kLoginSeen); // the login gate shows again
    // t368: the folders/list choice stays after logout (asked only once ever; Settings changes it).
    await _setAccount(null);
    Presence.I.afterSignOut();
  }

  /// Tests: stands in for each delete step ('server', 'firebase', 'reauth', 'disconnect');
  /// throw `FirebaseAuthException(code: 'requires-recent-login')` from 'firebase' to test reauth.
  @visibleForTesting
  Future<void> Function(String step)? debugDeleteStep;
  @visibleForTesting
  final List<String> debugDeleteCalls = [];

  /// Test hook: the id token sent to /account/delete when [debugDeleteStep] is set.
  String? debugIdToken = 'tok';

  /// Tests: last Google sign-in time used to decide the 5-minute re-auth window.
  @visibleForTesting
  DateTime? debugLastSignInAt;

  /// Tests: stand-in for `FirebaseAnalytics.instance.appInstanceId`.
  @visibleForTesting
  Future<String?> Function()? debugAppInstanceId;

  static const recentLoginWindow = Duration(minutes: 5);

  /// Play account deletion ("खाता हटाएँ"): confirm, fresh (or re-authed) token,
  /// POST /account/delete with id_token + app_instance_id. On 200: sign out, clear
  /// analytics identity, wipe local data, return to login. On 404 / plain 503
  /// (backend not live) show "अभी उपलब्ध नहीं है।" and change nothing locally.
  /// Returns null on success, or a Hindi error.
  Future<String?> deleteAccount() async {
    if (kIsWeb || _windows) return _deleteAccountWeb();
    if (debugDeleteStep == null && !ready) return 'खाता अभी हटाया नहीं जा सकता (Firebase चालू नहीं)।';
    final deletingUid = uid;
    _gen++;
    busy = true;
    error = null;
    _stage('खाता हटाया जा रहा है…');
    Future<void> run(String name, Future<void> Function() real) {
      debugDeleteCalls.add(name);
      return debugDeleteStep != null ? debugDeleteStep!(name) : real();
    }

    Future<void> reauth() => run('reauth', () async {
      await _gReady();
      final acc = await GoogleSignIn.instance.authenticate();
      final t = acc.authentication.idToken;
      if (t == null || t.isEmpty) throw StateError('no-id-token');
      await FirebaseAuth.instance.currentUser?.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: t));
    });

    Future<String?> freshToken() async {
      try {
        if (debugDeleteStep != null) return debugIdToken;
        return ready ? await FirebaseAuth.instance.currentUser?.getIdToken(true) : null;
      } catch (e) {
        log('account delete: token: $e');
        return null;
      }
    }

    Future<String?> appInstanceId() async {
      try {
        if (debugAppInstanceId != null) return await debugAppInstanceId!();
        return await Analytics.appInstanceIdLoader?.call();
      } catch (_) {
        return null;
      }
    }

    bool needsReauthNow() {
      final last = debugLastSignInAt ??
          (debugDeleteStep != null ? null : FirebaseAuth.instance.currentUser?.metadata.lastSignInTime);
      if (last == null) return false;
      return DateTime.now().difference(last) > recentLoginWindow;
    }

    try {
      if (needsReauthNow()) await reauth();
      var tok = await freshToken();
      final inst = await appInstanceId();
      debugDeleteCalls.add('server');
      var r = await SupportService.I.deleteAccountData(tok, appInstanceId: inst);
      if (r.status == 401 && r.code == 'recent_login_required') {
        await reauth();
        tok = await freshToken();
        debugDeleteCalls.add('server');
        r = await SupportService.I.deleteAccountData(tok, appInstanceId: inst);
      }
      if (r.status != 200) {
        log('account delete: server ${r.status} ${r.code} data_deleted=${r.dataDeleted}');
        return error = SupportService.deleteErrorText(r.status, r.code, dataDeleted: r.dataDeleted);
      }
      try {
        await run('disconnect', () async {
          await _gReady();
          await GoogleSignIn.instance.disconnect();
        });
      } catch (e) {
        log('account delete: disconnect: $e');
      }
      try {
        if (debugDeleteStep == null) await FirebaseAuth.instance.signOut();
      } catch (_) {}
      Analytics.clearIdentityForDelete();
      await LocalDataWipe.afterAccountDelete(uid: deletingUid);
      busy = false;
      stage = null;
      await Store.I.remove(Store.kLoginSeen);
      await _setAccount(null);
      return null;
    } on GoogleSignInException catch (e) {
      log('account delete: reauth: ${e.code.name}');
      return error = 'खाता हटाने के लिए Google से दोबारा पुष्टि ज़रूरी है। कृपया फिर कोशिश करें।';
    } catch (e) {
      log('account delete failed: $e');
      recordError(e, StackTrace.current);
      return error = 'खाता हटाया नहीं जा सका। कृपया फिर कोशिश करें।';
    } finally {
      busy = false;
      stage = null;
      notifyListeners();
    }
  }

  /// A fresh Firebase ID token (for the server's Firebase verify), or null.
  Future<String?> idToken() async {
    try {
      return ready ? await FirebaseAuth.instance.currentUser?.getIdToken() : null;
    } catch (_) {
      return null;
    }
  }

  /// Presence accepts only a signed-in Google Firebase principal, never an OAuth token.
  Future<String?> googleIdToken({bool forceRefresh = false}) async {
    try {
      if (!ready || !signedIn) return null;
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.providerData.any((p) => p.providerId == 'google.com')) return null;
      final result = await user.getIdTokenResult(forceRefresh);
      return result.signInProvider == 'google.com' ? result.token : null;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ push topics
  Set<String> get topics {
    final j = _decode(Store.I.getString(kPush));
    if (j is List) {
      return {
        PushTopics.all,
        for (final e in j)
          if (e is String && PushTopics.every.contains(e)) e,
      };
    }
    return {...PushTopics.every};
  }

  bool subscribed(String t) => topics.contains(t);

  Future<void> setTopic(String t, bool on) async {
    final s = topics;
    on ? s.add(t) : s.remove(t);
    await Store.I.setString(kPush, jsonEncode(s.toList()..sort()));
    notifyListeners();
    if (kIsWeb || !ready || !RemoteConfig.I.notificationsEnabled) return; // web: a setting only, no push
    try {
      if (on) {
        await FirebaseMessaging.instance.requestPermission();
        await FirebaseMessaging.instance.subscribeToTopic(t);
      } else {
        await FirebaseMessaging.instance.unsubscribeFromTopic(t);
      }
    } catch (e) {
      log('fcm: $t: $e');
    }
  }

  bool? _pushOn;

  /// Subscribes to the chosen topics, or unsubscribes from every topic when
  /// `flags.notifications_enabled === false` (CONTRACT §6.1). Re-run on config change.
  Future<void> syncTopics() async {
    if (kIsWeb || !ready) return;
    final on = RemoteConfig.I.notificationsEnabled;
    _pushOn = on;
    try {
      final m = FirebaseMessaging.instance;
      final want = on ? topics : <String>{};
      for (final t in PushTopics.every) {
        want.contains(t) ? await m.subscribeToTopic(t) : await m.unsubscribeFromTopic(t);
      }
    } catch (e) {
      log('fcm: sync: $e');
    }
  }

  void _onConfig() {
    if (ready && _pushOn != RemoteConfig.I.notificationsEnabled) unawaited(syncTopics());
  }

  /// `data {topic, id?}` → the screen to open (CONTRACT §6.3), or null.
  static String? linkFor(Map<String, dynamic> data) {
    final id = '${data['id'] ?? ''}'.trim();
    if (id.isEmpty || !RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(id)) return null;
    final kind = '${data['kind'] ?? data['type'] ?? ''}';
    if (kind == 'granth') return '#/pramans?granth=$id';
    return switch ('${data['topic'] ?? ''}') {
      PushTopics.newTopic || PushTopics.trending => '#/pramans?topic=$id',
      _ => kind == 'topic' ? '#/pramans?topic=$id' : '#/pramans?id=$id',
    };
  }

  void _openMessage(RemoteMessage m) {
    final l = linkFor(m.data);
    if (l != null) AppNav.I.openLink(l);
  }

  Future<void> _initMessaging() async {
    RemoteConfig.I.addListener(_onConfig);
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n != null && (n.title ?? n.body) != null) Toast.show([n.title, n.body].whereType<String>().join(' · '));
      });
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) _openMessage(first);
    } catch (e) {
      log('fcm: init: $e');
    }
  }


  // ------------------------------------------------------------------ Windows build
  // Firebase Auth only. Google sign-in: system browser → hosted helper page → loopback token →
  // signInWithCredential. No google_sign_in, Analytics, Crashlytics or push plugins on Windows.

  /// Tests: replaces the browser + loopback step and returns a Firebase ID token.
  @visibleForTesting
  Future<String> Function()? debugWindowsSignIn;

  Future<void> _initWindows() async {
    if (ready) return;
    final project = kFbProjectId.isEmpty ? 'granth-management' : kFbProjectId;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: kFbApiKey.isEmpty ? kPublicFbApiKey : kFbApiKey,
          appId: kFbAppId.isEmpty ? kPublicFbWebAppId : kFbAppId,
          messagingSenderId: kFbSenderId.isEmpty ? '386256348529' : kFbSenderId,
          projectId: project,
          authDomain: kFbAuthDomain.isEmpty ? '$project.firebaseapp.com' : kFbAuthDomain,
          storageBucket: kFbStorageBucket.isEmpty ? '$project.firebasestorage.app' : kFbStorageBucket,
        ),
      ).timeout(const Duration(seconds: 8));
      ready = true;
    } catch (e) {
      log('firebase: windows init: $e');
      return;
    }
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null && _account != null) await _setAccount(null);
      if (u != null && u.email != null) await _setAccount(AccountInfo(email: u.email!, name: u.displayName ?? '', photo: u.photoURL ?? ''));
    } catch (_) {}
    notifyListeners();
  }

  Future<String?> _signInWindows() async {
    if (busy) return null;
    final gen = ++_gen;
    busy = true;
    error = null;
    _stage('ब्राउज़र में Google लॉगिन खोल रहे हैं…');
    try {
      if (!ready) {
        await init().timeout(const Duration(seconds: 10));
        if (!ready && debugWindowsSignIn == null) return error = 'लॉगिन अभी उपलब्ध नहीं है (Firebase चालू नहीं)।';
      }
      final token = debugWindowsSignIn != null
          ? await debugWindowsSignIn!()
          : await windowsGoogleIdToken(
              openBrowser: (url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            );
      _stage('खाता मिला, लॉगिन हो रहा है…');
      if (debugWindowsSignIn != null) {
        await _setAccount(const AccountInfo(email: 'windows-test@example.com'));
        return null;
      }
      final cred = await FirebaseAuth.instance
          .signInWithCredential(GoogleAuthProvider.credential(idToken: token))
          .timeout(const Duration(seconds: 15));
      final u = cred.user;
      if (u == null) return error = kSignInFailed;
      if (gen != _gen) {
        await FirebaseAuth.instance.signOut().catchError((Object _) {});
        return null;
      }
      await _setAccount(AccountInfo(email: u.email ?? '', name: u.displayName ?? '', photo: u.photoURL ?? ''));
      return null;
    } on DesktopSignInCancelled catch (e) {
      log('windows sign-in cancelled: ${e.reason}');
      return error = e.reason == 'timeout' ? 'लॉगिन का समय पूरा हो गया। दोबारा कोशिश करें।' : 'Google लॉगिन पूरा नहीं हुआ। दोबारा कोशिश करें।';
    } on FirebaseAuthException catch (e) {
      log('windows firebase sign-in failed: ${e.code}');
      return error = 'लॉगिन नहीं हो सका (${e.code})। कृपया दोबारा प्रयास करें।';
    } catch (e) {
      log('windows sign-in failed: $e');
      return error = 'Google लॉगिन नहीं हो सका। कृपया दोबारा प्रयास करें।';
    } finally {
      busy = false;
      stage = null;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ web build
  // Firebase Auth only (Google sign-in with the web popup). No Analytics, no Crashlytics, no
  // push, no presence, no device key.

  Future<void> _initWeb() async {
    if (ready) return;
    if (kFbApiKey.isEmpty || kFbAppId.isEmpty) {
      log('firebase: web config missing (build without --dart-define values)');
      return;
    }
    // Dec 15 (t715u): CI passes every --dart-define even when a secret is empty, and an empty
    // value does NOT fall back to String.fromEnvironment's defaultValue. An empty authDomain made
    // signInWithPopup fail with auth/auth-domain-config-required, so each public, non-secret
    // part of the web config now falls back to the granth-management defaults here.
    final project = kFbProjectId.isEmpty ? 'granth-management' : kFbProjectId;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: kFbApiKey,
          appId: kFbAppId,
          messagingSenderId: kFbSenderId.isEmpty ? '386256348529' : kFbSenderId,
          projectId: project,
          authDomain: kFbAuthDomain.isEmpty ? '$project.firebaseapp.com' : kFbAuthDomain,
          storageBucket: kFbStorageBucket.isEmpty ? '$project.firebasestorage.app' : kFbStorageBucket,
        ),
      ).timeout(const Duration(seconds: 8));
      ready = true;
    } catch (e) {
      log('firebase: init: $e');
      return;
    }
    // Not awaited: main() waits for init() on web, and the first frame must not wait for auth.
    unawaited(() async {
      try {
        // The signed-in Firebase user wins over the cached copy (also after a redirect sign-in).
        final u = await FirebaseAuth.instance.authStateChanges().first.timeout(const Duration(seconds: 6));
        if (u == null && _account != null) await _setAccount(null);
        if (u != null && u.email != null) await _setAccount(AccountInfo(email: u.email!, name: u.displayName ?? '', photo: u.photoURL ?? ''));
      } catch (_) {}
      _settleAuth();
      notifyListeners();
    }());
    notifyListeners();
  }

  /// Google sign-in through the Firebase web popup. Returns null on success, or a Hindi message.
  Future<String?> _signInWeb() async {
    if (busy) return null;
    busy = true;
    error = null;
    _stage('Google से जुड़ रहे हैं…');
    try {
      final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
      if (!ready) {
        // Dec 13: the click's user activation is gone after an await, so a popup now would be
        // blocked (the old "first try fails" on web). Finish start-up, then use the redirect flow.
        await init();
        if (!ready) return error = 'लॉगिन अभी उपलब्ध नहीं है (Firebase चालू नहीं)।';
        await FirebaseAuth.instance.signInWithRedirect(provider);
        return null;
      }
      final UserCredential cred;
      try {
        // No await before this line: the popup opens inside the same click.
        cred = await FirebaseAuth.instance.signInWithPopup(provider);
      } on FirebaseAuthException catch (e) {
        if (e.code != 'popup-blocked' && e.code != 'operation-not-supported-in-this-environment') rethrow;
        await FirebaseAuth.instance.signInWithRedirect(provider);
        return null;
      }
      final u = cred.user;
      if (u == null) return error = kSignInFailed;
      await _setAccount(AccountInfo(email: u.email ?? '', name: u.displayName ?? '', photo: u.photoURL ?? ''));
      return null;
    } on FirebaseAuthException catch (e) {
      log('firebase auth sign-in failed: ${e.code} ${e.message ?? ''}');
      if (e.code == 'popup-closed-by-user' || e.code == 'cancelled-popup-request') return error = 'लॉगिन रद्द हो गया।';
      if (e.code == 'network-request-failed') return error = 'इंटरनेट नहीं मिला — कनेक्शन जाँचकर दोबारा प्रयास करें।';
      if (e.code == 'web-storage-unsupported') return error = 'ब्राउज़र ने storage/cookies रोकी हैं (private mode?) — सामान्य टैब में खोलकर दोबारा प्रयास करें।';
      if (e.code == 'popup-blocked') return error = 'ब्राउज़र ने popup रोक दिया है — popup की अनुमति दें और दोबारा कोशिश करें।';
      if (e.code == 'unauthorized-domain') return error = 'यह वेबसाइट अभी Firebase में जोड़ी नहीं गई है (Authorized domains)।';
      return error = 'लॉगिन नहीं हो सका (${e.code})। कृपया दोबारा प्रयास करें।';
    } catch (e) {
      log('sign-in failed: $e');
      return error = 'Google लॉगिन नहीं हो सका। कृपया दोबारा प्रयास करें।';
    } finally {
      busy = false;
      stage = null;
      notifyListeners();
    }
  }

  Future<void> _signOutWeb() async {
    try {
      if (ready) await FirebaseAuth.instance.signOut();
    } catch (e) {
      log('sign-out: $e');
    }
    busy = false;
    error = null;
    stage = null;
    await Store.I.remove(Store.kLoginSeen);
    await _setAccount(null);
  }

  /// Web account deletion: POST /account/delete to the Worker with a fresh Firebase id token.
  Future<String?> _deleteAccountWeb() async {
    if (!ready) return 'खाता अभी हटाया नहीं जा सकता (Firebase चालू नहीं)।';
    final deletingUid = uid;
    busy = true;
    error = null;
    _stage('खाता हटाया जा रहा है…');
    try {
      final tok = await FirebaseAuth.instance.currentUser?.getIdToken(true);
      final r = await SupportService.I.deleteAccountData(tok, appInstanceId: null);
      if (r.status != 200) {
        log('account delete: server ${r.status} ${r.code}');
        return error = SupportService.deleteErrorText(r.status, r.code, dataDeleted: r.dataDeleted);
      }
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      await Analytics.I.rotateInstallId();
      await LocalDataWipe.afterAccountDelete(uid: deletingUid);
      await Store.I.remove(Store.kLoginSeen);
      await _setAccount(null);
      return null;
    } catch (e) {
      log('account delete failed: $e');
      return error = 'खाता हटाया नहीं जा सका। कृपया फिर कोशिश करें।';
    } finally {
      busy = false;
      stage = null;
      notifyListeners();
    }
  }

  @visibleForTesting
  Future<void> debugSetAccount(AccountInfo? a) => _setAccount(a);

  /// For tests: a cold start (the account is read again from the saved settings).
  @visibleForTesting
  void debugForgetMemory() => _account = null;
}
