import '../util/io.dart';

import '../screens/bhakti_bodh.dart' show configuredBooks, bookFile;
import 'gallery_service.dart';
import 'storage.dart';

/// One user-downloaded book or PDF in app-private storage (no shared folders,
/// no extra permissions).
class StoredDoc {
  const StoredDoc({required this.id, required this.title, required this.path, required this.kind, required this.bytes, this.galleryId});

  final String id;
  final String title;
  final String path;
  final String kind; // book | granth-pdf | gallery-pdf
  final int bytes;
  final String? galleryId;
}

/// Lists, measures and deletes downloaded books/PDFs kept under [Store.root].
class StorageInventory {
  StorageInventory._();

  static String formatBytes(int b) {
    if (b >= 1 << 30) return '${(b / (1 << 30)).toStringAsFixed(1)} GB';
    if (b >= 10 << 20) return '${(b / (1 << 20)).toStringAsFixed(0)} MB';
    if (b >= 1 << 20) return '${(b / (1 << 20)).toStringAsFixed(1)} MB';
    if (b >= 1 << 10) return '${(b / (1 << 10)).toStringAsFixed(0)} KB';
    return '$b B';
  }

  static int _len(File f) {
    try {
      return f.existsSync() ? f.lengthSync() : 0;
    } catch (_) {
      return 0;
    }
  }

  static int dirBytes(String path) {
    var n = 0;
    final d = Directory(path);
    if (!d.existsSync()) return 0;
    try {
      for (final e in d.listSync(recursive: true, followLinks: false)) {
        if (e is File) {
          try {
            n += e.lengthSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return n;
  }

  /// Everything the app has written under its private root (pages, books, gallery, highlighter…).
  static int totalUsedBytes() {
    final root = Store.I.root.path;
    return dirBytes(Store.I.imagesDir) +
        dirBytes(Store.I.galleryDir) +
        dirBytes(Store.I.pdfDir) +
        dirBytes('$root/ebooks') +
        dirBytes('$root/highlighter');
  }

  static Future<List<StoredDoc>> listDocs() async {
    final out = <StoredDoc>[];
    final seen = <String>{};

    void add(StoredDoc d) {
      if (d.bytes <= 0 || !seen.add(d.path)) return;
      out.add(d);
    }

    for (final b in configuredBooks()) {
      final f = bookFile(b);
      add(StoredDoc(id: 'book:${b.file}', title: b.title, path: f.path, kind: 'book', bytes: _len(f)));
    }

    final gp = Directory('${Store.I.root.path}/ebooks/granth-pdfs');
    if (gp.existsSync()) {
      for (final e in gp.listSync(followLinks: false)) {
        if (e is! File || !e.path.toLowerCase().endsWith('.pdf')) continue;
        final name = e.uri.pathSegments.isEmpty ? e.path : e.uri.pathSegments.last;
        add(StoredDoc(id: 'granth-pdf:$name', title: name, path: e.path, kind: 'granth-pdf', bytes: _len(e)));
      }
    }

    try {
      for (final g in await GalleryService.I.items()) {
        if (g.kind.name != 'pdf') continue;
        add(StoredDoc(id: 'gallery:${g.id}', title: g.title.isEmpty ? g.fileName : g.title, path: g.filePath, kind: 'gallery-pdf', bytes: _len(File(g.filePath)), galleryId: g.id));
      }
    } catch (_) {}

    out.sort((a, b) => b.bytes.compareTo(a.bytes));
    return out;
  }

  static void _deleteQuiet(FileSystemEntity e) {
    try {
      if (e.existsSync()) e.deleteSync(recursive: e is Directory);
    } catch (_) {}
  }

  static Future<void> delete(StoredDoc d) async {
    _deleteQuiet(File(d.path));
    if (d.kind == 'book') {
      final name = File(d.path).uri.pathSegments.isEmpty ? '' : File(d.path).uri.pathSegments.last;
      if (name.isNotEmpty) {
        _deleteQuiet(File('${Store.I.root.path}/ebooks/covers/$name.jpg'));
        _deleteQuiet(Directory('${Store.I.root.path}/ebooks/pages/$name'));
        _deleteQuiet(File('${d.path}.part'));
      }
    }
    if (d.galleryId != null && d.galleryId!.isNotEmpty) {
      try {
        await GalleryService.I.remove(d.galleryId!);
      } catch (_) {}
    }
  }

  static Future<void> clearAll() async {
    for (final d in await listDocs()) {
      await delete(d);
    }
  }
}
