import 'web_io.dart';

/// Web build: "folders" are in-memory (this tab only); see web_io.dart.
Future<Directory> getApplicationDocumentsDirectory() async => Directory('/granth/docs');
Future<Directory> getApplicationSupportDirectory() async => Directory('/granth/support');
Future<Directory> getTemporaryDirectory() async => Directory('/granth/tmp');
