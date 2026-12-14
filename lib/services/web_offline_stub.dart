import 'dart:typed_data';

/// Native / VM stand-in: nothing is stored in a browser here.
class WebOffline {
  WebOffline._();
  static bool get supported => false;
  static bool get swActive => false;
  static Future<bool> savePage(String url, {bool Function(Uint8List bytes)? check}) async => false;
  static Future<Set<String>> savedUrls() async => const {};
  static Future<Uint8List?> read(String url) async => null;
  static Future<void> drop(String url) async {}
  static Future<void> clear() async {}
  static Future<({int? usage, int? quota})> estimate() async => (usage: null, quota: null);
  static Future<bool> persist() async => false;
  static Future<void> warmShell() async {}
}
