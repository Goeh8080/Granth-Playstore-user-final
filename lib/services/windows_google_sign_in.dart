/// Dec 19: Google sign-in for the Windows desktop build.
///
/// Windows has no google_sign_in plugin, and Firebase Auth on Windows cannot run the Google
/// provider flow. The app therefore opens the system browser on the hosted helper page
/// (web/desktop-login.html on Firebase Hosting), which signs in with the normal Firebase web
/// Google popup and sends the Firebase ID token back to a one-shot loopback server
/// (`http://127.0.0.1:<random port>/callback?state=…`). The token is then exchanged with
/// Firebase Auth through signInWithCredential, so the Windows user gets the same Firebase uid.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../util/io.dart';

const String kDesktopLoginPage = 'https://granth-management.web.app/desktop-login.html';

class DesktopSignInCancelled implements Exception {
  const DesktopSignInCancelled(this.reason);
  final String reason;
  @override
  String toString() => 'DesktopSignInCancelled($reason)';
}

String _randomState() {
  final r = Random.secure();
  return base64Url.encode(List<int>.generate(24, (_) => r.nextInt(256))).replaceAll('=', '');
}

const _donePage = '<!doctype html><html lang="hi"><head><meta charset="utf-8"><title>ग्रंथ</title></head>'
    '<body style="font-family:system-ui,sans-serif;background:#fbf3e4;color:#5a1a1a;text-align:center;padding-top:80px">'
    '<h2>लॉगिन पूरा हुआ</h2><p>यह टैब बंद करके ग्रंथ ऐप पर वापस जाएँ।</p></body></html>';

/// Opens the browser via [openBrowser] and waits for the Firebase ID token.
/// Throws [DesktopSignInCancelled] on error / timeout.
Future<String> windowsGoogleIdToken({
  required Future<bool> Function(String url) openBrowser,
  Duration timeout = const Duration(minutes: 4),
  String page = kDesktopLoginPage,
  void Function(String url)? onUrl,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final state = _randomState();
  final done = Completer<String>();
  final sub = server.listen((req) async {
    final res = req.response;
    try {
      if (req.uri.path != '/callback') {
        res.statusCode = HttpStatus.notFound;
        await res.close();
        return;
      }
      final qp = req.uri.queryParameters;
      res.headers.contentType = ContentType.html;
      if (qp['state'] != state) {
        res.statusCode = HttpStatus.forbidden;
        res.write('state mismatch');
        await res.close();
        return;
      }
      final tok = qp['id_token'] ?? '';
      res.write(_donePage);
      await res.close();
      if (done.isCompleted) return;
      if (tok.isEmpty) {
        done.completeError(DesktopSignInCancelled(qp['error'] ?? 'no-token'));
      } else {
        done.complete(tok);
      }
    } catch (_) {
      try {
        await res.close();
      } catch (_) {}
    }
  });
  try {
    final url = Uri.parse(page).replace(queryParameters: {'port': '${server.port}', 'state': state}).toString();
    onUrl?.call(url);
    final opened = await openBrowser(url);
    if (!opened) throw const DesktopSignInCancelled('browser-not-opened');
    return await done.future.timeout(timeout, onTimeout: () => throw const DesktopSignInCancelled('timeout'));
  } finally {
    await sub.cancel();
    await server.close(force: true);
  }
}
