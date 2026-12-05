// Photo Highlighter benchmark host: runs the REAL HighlighterServer with the bundled assets.
// When HL_BENCH=1 it stays up until /tmp/hlbench/stop appears (driven by tool/hl_bench.mjs).
// Otherwise this is a short smoke: start, write the port, stop.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granthprabandhan/highlighter/highlighter_server.dart';

void main() {
  test('highlighter bench host', () async {
    final s = HighlighterServer(
      cacheDir: Directory('/tmp/hlbench/cache'),
      loadAsset: (k) async => ByteData.sublistView(Uint8List.fromList(File(k).readAsBytesSync())),
    );
    final live = Platform.environment['HL_BENCH'] == '1';
    final stop = File('/tmp/hlbench/stop');
    if (stop.existsSync()) stop.deleteSync();
    HighlighterServer.I = s;
    final u = await s.start();
    Directory('/tmp/hlbench').createSync(recursive: true);
    File('/tmp/hlbench/port').writeAsStringSync('${u.port}');
    expect(u.port, greaterThan(0));
    if (live) {
      while (!stop.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    await s.stop();
  }, timeout: Timeout(Duration(minutes: Platform.environment['HL_BENCH'] == '1' ? 20 : 1)));
}
