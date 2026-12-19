import 'dart:async';
import 'dart:convert';
import '../util/io.dart';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config.dart' show kAdminBase, kAppKey;
import 'firebase_bridge.dart';
import 'storage.dart';

/// User profile stored in Backend Developer's D1 table (`GET/POST /user/profile`).
class UserProfile {
  const UserProfile({
    required this.name,
    required this.surname,
    required this.mobile,
    required this.age,
    required this.country,
    required this.state,
    required this.district,
    required this.city,
    this.createdAt,
    this.updatedAt,
  });

  final String name;
  final String surname;
  final String mobile;
  final int age;
  final String country;
  final String state;
  final String district;
  final String city;
  final String? createdAt;
  final String? updatedAt;

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'surname': surname.trim(),
    'mobile': mobile.trim(),
    'age': age,
    'country': country.trim(),
    'state': state.trim(),
    'district': district.trim(),
    'city': city.trim(),
  };

  static UserProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ageRaw = raw['age'];
    final age = ageRaw is int ? ageRaw : int.tryParse('${ageRaw ?? ''}') ?? 0;
    return UserProfile(
      name: '${raw['name'] ?? ''}'.trim(),
      surname: '${raw['surname'] ?? ''}'.trim(),
      mobile: '${raw['mobile'] ?? ''}'.trim(),
      age: age,
      country: '${raw['country'] ?? ''}'.trim(),
      state: '${raw['state'] ?? ''}'.trim(),
      district: '${raw['district'] ?? ''}'.trim(),
      city: '${raw['city'] ?? ''}'.trim(),
      createdAt: raw['created_at'] is String ? raw['created_at'] as String : null,
      updatedAt: raw['updated_at'] is String ? raw['updated_at'] as String : null,
    );
  }
}

/// Validates profile fields against the locked Worker contract.
/// Returns null if valid, or a Hindi error message.
String? validateUserProfile({
  required String name,
  required String surname,
  required String mobile,
  required String ageText,
  required String country,
  required String state,
  required String district,
  required String city,
}) {
  bool badLen(String s, int min, int max) {
    final t = s.trim();
    return t.length < min || t.length > max;
  }

  if (badLen(name, 1, 80)) return 'कृपया सही नाम लिखें (1–80 अक्षर)';
  if (badLen(surname, 1, 80)) return 'कृपया सही उपनाम / सरनेम लिखें (1–80 अक्षर)';
  if (badLen(mobile, 7, 20)) return 'कृपया सही मोबाइल नंबर लिखें (7–20 अंक)';
  final age = int.tryParse(ageText.trim());
  if (age == null || age < 5 || age > 120) return 'कृपया सही आयु लिखें (5–120 वर्ष)';
  if (badLen(country, 1, 80)) return 'कृपया देश का नाम लिखें';
  if (badLen(state, 1, 80)) return 'कृपया राज्य का नाम लिखें';
  if (badLen(district, 1, 80)) return 'कृपया ज़िला (जिला) लिखें';
  if (badLen(city, 1, 80)) return 'कृपया शहर / गाँव लिखें';
  return null;
}

/// Manages one-time post-Google-sign-in profile onboarding and Settings → Edit Profile.
///
/// Locked contract:
/// - `GET  /user/profile` (Bearer + X-App-Key) -> `{exists, completed, uid, profile}`
/// - `POST /user/profile` (Bearer + X-App-Key + optional body.id_token) -> `{ok, exists, completed, uid, profile}`
class UserProfileService extends ChangeNotifier {
  UserProfileService({
    Dio? dio,
    String? base,
    FirebaseBridge? auth,
    bool? enabled,
    Future<String?> Function()? tokenLoader,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 12),
               sendTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 15),
               responseType: ResponseType.plain,
               validateStatus: (s) => s != null && s < 600,
             ),
           ),
       base = (base ?? kAdminBase).replaceAll(RegExp(r'/+$'), ''),
       _auth = auth ?? FirebaseBridge.I,
       _tokenLoader = tokenLoader,
       enabled = enabled ?? (!kIsWeb ? !Platform.environment.containsKey('FLUTTER_TEST') : true);

  static UserProfileService I = UserProfileService();

  final Dio _dio;
  final String base;
  final FirebaseBridge _auth;
  final Future<String?> Function()? _tokenLoader;
  bool enabled;

  UserProfile? profile;
  bool completed = false;
  bool needsOnboarding = false;
  bool loading = false;
  String? _checkedUid;

  static String _doneKey(String uid) => 'user-profile-done-$uid';
  static String _dataKey(String uid) => 'user-profile-data-$uid';

  Map<String, String> _headers(String token) => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
    if (kAppKey.isNotEmpty) 'X-App-Key': kAppKey.trim(),
  };

  Future<String?> _getToken() async {
    if (_tokenLoader != null) return _tokenLoader();
    final g = await _auth.googleIdToken();
    if (g != null && g.isNotEmpty) return g;
    return _auth.idToken();
  }

  UserProfile? _loadCachedProfile(String uid) {
    try {
      final raw = Store.I.getString(_dataKey(uid));
      if (raw == null || raw.isEmpty) return null;
      return UserProfile.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  bool _isCachedDone(String uid) => Store.I.getString(_doneKey(uid)) == '1';

  Future<void> _saveCache(String uid, UserProfile? p, bool isDone) async {
    if (isDone) {
      await Store.I.setString(_doneKey(uid), '1');
    }
    if (p != null) {
      await Store.I.setString(_dataKey(uid), jsonEncode(p.toJson()));
    }
  }

  /// Clears in-memory state on sign-out so the next account is checked freshly from the server.
  void resetForSignOut() {
    profile = null;
    completed = false;
    needsOnboarding = false;
    loading = false;
    _checkedUid = null;
    notifyListeners();
  }

  /// Checks whether the signed-in Google user needs to fill their profile.
  /// Always checks the backend when online so logout -> re-login never re-prompts
  /// once completed, and already-signed-in users who haven't filled it are prompted once.
  Future<void> checkIfNeeded({bool force = false}) async {
    if (!enabled) return;
    if (!_auth.signedIn) {
      if (_checkedUid != null || needsOnboarding) resetForSignOut();
      return;
    }
    final uid = _auth.uid;
    if (uid == null || uid.isEmpty) return;
    if (!force && _checkedUid == uid && !loading) return;

    // Seed from cache while checking server (only if previously confirmed completed).
    if (_isCachedDone(uid)) {
      completed = true;
      needsOnboarding = false;
      profile ??= _loadCachedProfile(uid);
    }

    loading = true;
    _checkedUid = uid;
    notifyListeners();

    try {
      final tok = await _getToken();
      if (tok == null || tok.isEmpty) {
        loading = false;
        notifyListeners();
        return;
      }
      final res = await _dio.get<String>(
        '$base/user/profile',
        options: Options(headers: _headers(tok)),
      );
      final code = res.statusCode ?? 0;
      if (code == 200) {
        final decoded = _decode(res.data);
        if (decoded is Map) {
          final isDone = decoded['completed'] == true || decoded['exists'] == true;
          final p = UserProfile.fromJson(decoded['profile']);
          profile = p ?? profile;
          completed = isDone;
          needsOnboarding = !isDone;
          if (isDone) await _saveCache(uid, profile, true);
        }
      } else {
        // 401/404/429/503: fail gracefully so the user is never blocked offline or during deploy.
        if (code == 503 || code == 404 || code == 429) {
          needsOnboarding = false;
        }
      }
    } catch (_) {
      // Network/offline: do not block the user.
      needsOnboarding = false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Fetches the latest profile for Settings → Edit Profile.
  Future<UserProfile?> fetchLatest() async {
    await checkIfNeeded(force: true);
    return profile;
  }

  /// Saves the profile to `POST /user/profile`. Returns null on success or a Hindi error message.
  Future<String?> save(UserProfile next) async {
    final err = validateUserProfile(
      name: next.name,
      surname: next.surname,
      mobile: next.mobile,
      ageText: '${next.age}',
      country: next.country,
      state: next.state,
      district: next.district,
      city: next.city,
    );
    if (err != null) return err;

    final tok = await _getToken();
    if (tok == null || tok.isEmpty) {
      return 'कृपया पहले Google से लॉगिन करें।';
    }

    loading = true;
    notifyListeners();
    try {
      final body = <String, dynamic>{
        ...next.toJson(),
        'id_token': tok,
      };
      final res = await _dio.post<String>(
        '$base/user/profile',
        data: jsonEncode(body),
        options: Options(headers: _headers(tok)),
      );
      final code = res.statusCode ?? 0;
      if (code == 200) {
        final decoded = _decode(res.data);
        final saved = (decoded is Map ? UserProfile.fromJson(decoded['profile']) : null) ?? next;
        profile = saved;
        completed = true;
        needsOnboarding = false;
        final uid = _auth.uid;
        if (uid != null && uid.isNotEmpty) {
          await _saveCache(uid, saved, true);
        }
        return null;
      }
      if (code == 401) return 'लॉगिन सत्र समाप्त हो गया है — कृपया दोबारा लॉगिन करें।';
      if (code == 422) return 'कृपया सभी फ़ील्ड सही से भरें।';
      if (code == 429) return 'बहुत बार प्रयास किया गया — थोड़ी देर बाद कोशिश करें।';
      if (code == 503) return 'सेवा अभी उपलब्ध नहीं है — थोड़ी देर बाद फिर कोशिश करें।';
      return 'प्रोफ़ाइल सहेजी नहीं जा सकी (त्रुटि $code)।';
    } catch (_) {
      return 'इंटरनेट उपलब्ध नहीं है — कृपया थोड़ी देर बाद फिर कोशिश करें।';
    } finally {
      loading = false;
      notifyListeners();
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
