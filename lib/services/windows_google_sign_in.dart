/// Dec 19: Google sign-in for the Windows desktop build.
///
/// Windows has no google_sign_in plugin, and Firebase Auth on Windows cannot run the Google
/// provider flow. The app therefore opens the system browser on the hosted helper page
/// (web/desktop-login.html on Firebase Hosting), which signs in with the normal Firebase web
/// Google popup and sends the Firebase ID token back to a one-shot loopback server
/// (`http://127.0.0.1:<random port>/callback?state=…`). The token is then exchanged with
/// Firebase Auth through signInWithCredential, so the Windows user gets the same Firebase uid.
///
/// The loopback server needs `dart:io`, so the implementation is picked per platform:
/// [windows_google_sign_in_io.dart] on Android / Windows / tests, and a no-op stub on the web
/// (Dec 19 fix: the web dart2js build failed on the `dart:io` types).
library;

export 'windows_google_sign_in_common.dart';
export 'windows_google_sign_in_io.dart' if (dart.library.js_interop) 'windows_google_sign_in_stub.dart';
