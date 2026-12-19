/// Dec 19: shared, platform-neutral parts of the Windows Google sign-in (browser helper page).
/// Used by both the native loopback implementation and the web stub.
library;

const String kDesktopLoginPage = 'https://granth-management.web.app/desktop-login.html';

class DesktopSignInCancelled implements Exception {
  const DesktopSignInCancelled(this.reason);
  final String reason;
  @override
  String toString() => 'DesktopSignInCancelled($reason)';
}
