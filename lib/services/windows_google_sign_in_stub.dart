/// Web stub of the Windows Google sign-in. The web build signs in with the normal Firebase
/// popup, so the loopback browser-helper flow is never used here; this only keeps the shared
/// code compilable with dart2js (no `dart:io` on the web).
library;

import 'windows_google_sign_in_common.dart';

export 'windows_google_sign_in_common.dart';

/// Never called on the web (FirebaseBridge routes web sign-in to the popup flow).
Future<String> windowsGoogleIdToken({
  required Future<bool> Function(String url) openBrowser,
  Duration timeout = const Duration(minutes: 4),
  String page = kDesktopLoginPage,
  void Function(String url)? onUrl,
}) async =>
    throw const DesktopSignInCancelled('unsupported-on-web');
