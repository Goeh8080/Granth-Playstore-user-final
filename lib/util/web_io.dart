/// Browser stand-in for the parts of `dart:io` the shared code uses. Files live in memory
/// (this tab only), so caches simply refill after a reload. Nothing here touches the network
/// or the disk, and nothing is sent anywhere.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:video_player/video_player.dart';

class Platform {
  static const bool isAndroid = false;
  static const bool isIOS = false;
  static const bool isWindows = false;
  static const bool isLinux = false;
  static const bool isMacOS = false;
  static const Map<String, String> environment = <String, String>{};
  static const String operatingSystem = 'web';
}

class OSError {
  const OSError([this.message = '', this.errorCode = -1]);
  final String message;
  final int errorCode;
}

class FileSystemException implements Exception {
  const FileSystemException([this.message = '', this.path = '', this.osError]);
  final String message;
  final String? path;
  final OSError? osError;
  @override
  String toString() => 'FileSystemException: $message, path = $path';
}

class SocketException implements Exception {
  const SocketException(this.message);
  final String message;
  @override
  String toString() => 'SocketException: $message';
}

class HttpException implements Exception {
  const HttpException(this.message, {this.uri});
  final String message;
  final Uri? uri;
  @override
  String toString() => 'HttpException: $message';
}

class HandshakeException implements Exception {
  const HandshakeException([this.message = '']);
  final String message;
}

class FileMode {
  const FileMode._();
  static const read = FileMode._();
  static const write = FileMode._();
  static const append = FileMode._();
  static const writeOnly = FileMode._();
  static const writeOnlyAppend = FileMode._();
}

enum FileSystemEntityType { file, directory, link, notFound }

class FileStat {
  const FileStat._(this.size, this.modified, this.type);
  final int size;
  final DateTime modified;
  final FileSystemEntityType type;
}

class _Mem {
  static final Map<String, Uint8List> files = {};
  static final Map<String, DateTime> times = {};
  static final Set<String> dirs = {'/'};
  static String norm(String p) {
    var s = p.replaceAll('\\', '/');
    if (!s.startsWith('/')) s = '/$s';
    while (s.contains('//')) {
      s = s.replaceAll('//', '/');
    }
    if (s.length > 1 && s.endsWith('/')) s = s.substring(0, s.length - 1);
    return s;
  }

  static String parentOf(String p) {
    final i = p.lastIndexOf('/');
    return i <= 0 ? '/' : p.substring(0, i);
  }

  static void mkdirs(String p) {
    var cur = norm(p);
    while (cur != '/' && dirs.add(cur)) {
      cur = parentOf(cur);
    }
  }
}

abstract class FileSystemEntity {
  FileSystemEntity(String path) : path = _Mem.norm(path);
  final String path;
  Uri get uri => Uri.file(path);
  Directory get parent => Directory(_Mem.parentOf(path));
  FileSystemEntity get absolute => this;
  bool existsSync();
  Future<bool> exists() async => existsSync();
  void deleteSync({bool recursive = false});
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    deleteSync(recursive: recursive);
    return this;
  }

  static bool isDirectorySync(String path) => _Mem.dirs.contains(_Mem.norm(path));
  static bool isFileSync(String path) => _Mem.files.containsKey(_Mem.norm(path));
}

class File extends FileSystemEntity {
  File(super.path);

  @override
  bool existsSync() => _Mem.files.containsKey(path);
  int lengthSync() {
    final b = _Mem.files[path];
    if (b == null) throw FileSystemException('Cannot retrieve length of file', path);
    return b.length;
  }

  Future<int> length() async => lengthSync();
  DateTime lastModifiedSync() => _Mem.times[path] ?? DateTime.fromMillisecondsSinceEpoch(0);
  Future<DateTime> lastModified() async => lastModifiedSync();
  void setLastModifiedSync(DateTime t) => _Mem.times[path] = t;
  FileStat statSync() => existsSync()
      ? FileStat._(lengthSync(), lastModifiedSync(), FileSystemEntityType.file)
      : FileStat._(0, DateTime.fromMillisecondsSinceEpoch(0), FileSystemEntityType.notFound);
  Future<FileStat> stat() async => statSync();

  void createSync({bool recursive = false, bool exclusive = false}) {
    if (recursive) _Mem.mkdirs(_Mem.parentOf(path));
    _Mem.files.putIfAbsent(path, () => Uint8List(0));
    _Mem.times[path] = DateTime.now();
  }

  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    createSync(recursive: recursive);
    return this;
  }

  @override
  void deleteSync({bool recursive = false}) {
    if (_Mem.files.remove(path) == null) throw FileSystemException('Cannot delete file', path);
    _Mem.times.remove(path);
  }

  Uint8List readAsBytesSync() {
    final b = _Mem.files[path];
    if (b == null) throw FileSystemException('Cannot open file', path);
    return b;
  }

  Future<Uint8List> readAsBytes() async => readAsBytesSync();
  String readAsStringSync({Encoding encoding = utf8}) => encoding.decode(readAsBytesSync());
  Future<String> readAsString({Encoding encoding = utf8}) async => readAsStringSync(encoding: encoding);

  void writeAsBytesSync(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) {
    final data = Uint8List.fromList(bytes);
    if (mode == FileMode.append && _Mem.files.containsKey(path)) {
      final old = _Mem.files[path]!;
      _Mem.files[path] = Uint8List.fromList([...old, ...data]);
    } else {
      _Mem.files[path] = data;
    }
    _Mem.times[path] = DateTime.now();
  }

  Future<File> writeAsBytes(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) async {
    writeAsBytesSync(bytes, mode: mode);
    return this;
  }

  void writeAsStringSync(String s, {FileMode mode = FileMode.write, Encoding encoding = utf8, bool flush = false}) => writeAsBytesSync(encoding.encode(s), mode: mode);
  Future<File> writeAsString(String s, {FileMode mode = FileMode.write, Encoding encoding = utf8, bool flush = false}) async {
    writeAsStringSync(s, mode: mode, encoding: encoding);
    return this;
  }

  Stream<List<int>> openRead([int? start, int? end]) async* {
    final b = readAsBytesSync();
    yield Uint8List.sublistView(b, start ?? 0, end ?? b.length);
  }

  IOSink openWrite({FileMode mode = FileMode.write, Encoding encoding = utf8}) {
    if (mode == FileMode.write || !existsSync()) writeAsBytesSync(const <int>[]);
    return IOSink._(this);
  }

  RandomAccessFile openSync({FileMode mode = FileMode.read}) {
    if (mode == FileMode.write) writeAsBytesSync(const <int>[]);
    return RandomAccessFile._(this);
  }

  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async => openSync(mode: mode);

  File renameSync(String newPath) {
    final b = _Mem.files.remove(path);
    if (b == null) throw FileSystemException('Cannot rename file', path);
    final n = _Mem.norm(newPath);
    _Mem.files[n] = b;
    _Mem.times[n] = DateTime.now();
    return File(n);
  }

  Future<File> rename(String newPath) async => renameSync(newPath);
  File copySync(String newPath) {
    final n = _Mem.norm(newPath);
    _Mem.files[n] = Uint8List.fromList(readAsBytesSync());
    _Mem.times[n] = DateTime.now();
    return File(n);
  }

  Future<File> copy(String newPath) async => copySync(newPath);
}

class IOSink {
  IOSink._(this._f);
  final File _f;
  void add(List<int> data) => _f.writeAsBytesSync(data, mode: FileMode.append);
  void write(Object? o) => add(utf8.encode('$o'));
  void writeln([Object? o = '']) => add(utf8.encode('$o\n'));
  Future<void> addStream(Stream<List<int>> s) async {
    await for (final c in s) {
      add(c);
    }
  }

  Future<void> flush() async {}
  Future<void> close() async {}
}

class RandomAccessFile {
  RandomAccessFile._(this._f);
  final File _f;
  int _pos = 0;
  Uint8List readSync(int count) {
    final b = _f.readAsBytesSync();
    final end = (_pos + count).clamp(0, b.length);
    final out = Uint8List.sublistView(b, _pos.clamp(0, b.length), end);
    _pos = end;
    return out;
  }

  Future<Uint8List> read(int count) async => readSync(count);
  void setPositionSync(int p) => _pos = p;
  Future<RandomAccessFile> setPosition(int p) async {
    _pos = p;
    return this;
  }

  int positionSync() => _pos;
  int lengthSync() => _f.lengthSync();
  Future<int> length() async => _f.lengthSync();
  void writeFromSync(List<int> data, [int start = 0, int? end]) {
    _f.writeAsBytesSync(data.sublist(start, end), mode: FileMode.append);
  }

  Future<RandomAccessFile> writeFrom(List<int> data, [int start = 0, int? end]) async {
    writeFromSync(data, start, end);
    return this;
  }

  void flushSync() {}
  Future<void> flush() async {}
  void closeSync() {}
  Future<void> close() async {}
}

class Directory extends FileSystemEntity {
  Directory(super.path);
  static Directory get systemTemp => Directory('/tmp');
  @override
  bool existsSync() => _Mem.dirs.contains(path);
  void createSync({bool recursive = false}) => _Mem.mkdirs(path);
  Future<Directory> create({bool recursive = false}) async {
    createSync(recursive: recursive);
    return this;
  }

  Future<Directory> createTemp([String? prefix]) async {
    final d = Directory('$path/${prefix ?? ''}${DateTime.now().microsecondsSinceEpoch}');
    d.createSync(recursive: true);
    return d;
  }

  @override
  void deleteSync({bool recursive = false}) {
    final pre = path == '/' ? '/' : '$path/';
    _Mem.files.removeWhere((k, _) => k.startsWith(pre));
    _Mem.dirs.removeWhere((k) => k == path || k.startsWith(pre));
  }

  List<FileSystemEntity> listSync({bool recursive = false, bool followLinks = true}) {
    final pre = path == '/' ? '/' : '$path/';
    final out = <FileSystemEntity>[];
    for (final k in _Mem.files.keys) {
      if (!k.startsWith(pre)) continue;
      if (recursive || !k.substring(pre.length).contains('/')) out.add(File(k));
    }
    for (final k in _Mem.dirs) {
      if (k == path || !k.startsWith(pre)) continue;
      if (recursive || !k.substring(pre.length).contains('/')) out.add(Directory(k));
    }
    return out;
  }

  Stream<FileSystemEntity> list({bool recursive = false, bool followLinks = true}) => Stream.fromIterable(listSync(recursive: recursive));
  Directory renameSync(String newPath) => this;
  Future<Directory> rename(String newPath) async => this;
}

class ContentType {
  const ContentType(this.primaryType, this.subType, {this.charset});
  final String primaryType, subType;
  final String? charset;
  String get mimeType => '$primaryType/$subType';
  @override
  String toString() => mimeType;
}

class HttpDate {
  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  /// RFC 1123 ("Tue, 15 Nov 1994 08:12:31 GMT").
  static DateTime parse(String s) {
    final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d\d):(\d\d):(\d\d)').firstMatch(s);
    if (m == null) throw const FormatException('bad http date');
    final mo = _mon.indexOf(m[2]!) + 1;
    if (mo == 0) throw const FormatException('bad http date');
    return DateTime.utc(int.parse(m[3]!), mo, int.parse(m[1]!), int.parse(m[4]!), int.parse(m[5]!), int.parse(m[6]!));
  }
}

/// PDF generation is not part of the web build; these only exist so shared code compiles.
class ZLibDecoder {
  ZLibDecoder();
  List<int> convert(List<int> data) => throw UnsupportedError('zlib is not available on web');
}

class ZLibEncoder {
  ZLibEncoder({int level = 6});
  List<int> convert(List<int> data) => throw UnsupportedError('zlib is not available on web');
}

/// Upload compression is native-only (no usage data is sent from the web build).
class GZipCodec {
  const GZipCodec();
  List<int> encode(List<int> data) => throw UnsupportedError('gzip is not available on web');
  List<int> decode(List<int> data) => throw UnsupportedError('gzip is not available on web');
}

const GZipCodec gzip = GZipCodec();

/// `Image.file` / `SvgPicture.file` replacements: the "file" is in memory, so show its bytes.
class WebImage {
  static Widget file(
    File f, {
    Key? key,
    double? width,
    double? height,
    BoxFit? fit,
    AlignmentGeometry alignment = Alignment.center,
    int? cacheWidth,
    int? cacheHeight,
    FilterQuality filterQuality = FilterQuality.medium,
    bool gaplessPlayback = false,
    ImageErrorWidgetBuilder? errorBuilder,
    Widget Function(BuildContext, Widget, int?, bool)? frameBuilder,
    String? semanticLabel,
    bool excludeFromSemantics = false,
    Color? color,
    BlendMode? colorBlendMode,
    bool isAntiAlias = false,
  }) {
    final Uint8List bytes;
    try {
      bytes = f.readAsBytesSync();
    } catch (_) {
      return const SizedBox.shrink();
    }
    return Image.memory(bytes,
        key: key, width: width, height: height, fit: fit, alignment: alignment, cacheWidth: cacheWidth, cacheHeight: cacheHeight, filterQuality: filterQuality, gaplessPlayback: gaplessPlayback, errorBuilder: errorBuilder, frameBuilder: frameBuilder, semanticLabel: semanticLabel, excludeFromSemantics: excludeFromSemantics, color: color, colorBlendMode: colorBlendMode, isAntiAlias: isAntiAlias);
  }

  static Widget svg(File f, {double? width, double? height, BoxFit fit = BoxFit.contain, WidgetBuilder? placeholderBuilder}) {
    final Uint8List bytes;
    try {
      bytes = f.readAsBytesSync();
    } catch (_) {
      return placeholderBuilder != null ? Builder(builder: placeholderBuilder) : const SizedBox.shrink();
    }
    return SvgPicture.memory(bytes, width: width, height: height, fit: fit, placeholderBuilder: placeholderBuilder);
  }
}

/// Web build: in-memory "files" can not be played; callers stream the URL instead.
VideoPlayerController? fileVideo(File f, VideoPlayerOptions? options) => null;
