/// Web stand-ins with the same `convert` calls as `dart:io`'s ZLibDecoder / ZLibEncoder.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart' as ar;

class ZLibDecoder {
  ZLibDecoder();
  List<int> convert(List<int> data) => ar.ZLibDecoder().decodeBytes(data is Uint8List ? data : Uint8List.fromList(data));
}

class ZLibEncoder {
  ZLibEncoder({this.level = 6});
  final int level;
  List<int> convert(List<int> data) => ar.ZLibEncoder().encodeBytes(data is Uint8List ? data : Uint8List.fromList(data), level: level);
}
