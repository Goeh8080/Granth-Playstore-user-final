/// Android / Windows / tests: there is no browser page. Nothing is installed or sent.
library;

/// Listens to `visibilitychange` / `pagehide` / `pageshow`. Returns a function that removes them.
void Function() webLifecycleInstall({required void Function(bool visible) onVisibility, required void Function() onPageHide}) => () {};

/// `fetch(url, {method:'POST', keepalive:true, credentials:'omit'})`: the HTTP status, or null when
/// it could not be sent (so the caller may fall back to [webBeacon]).
Future<int?> webKeepalivePost(String url, String body, Map<String, String> headers) async => null;

/// `navigator.sendBeacon(url, body)` with a text/plain blob (no preflight, no custom headers: the
/// caller puts `app_key` in the body). True when the browser queued it.
bool webBeacon(String url, String body) => false;
