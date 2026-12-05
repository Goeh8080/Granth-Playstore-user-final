import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../services/admin_media.dart';
import '../services/content_manifest.dart';
import '../services/catalog_store.dart';
import '../services/file_actions.dart';
import '../services/storage.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/ebook_reader.dart';
import 'bhakti_bodh.dart' show GurujiBook;

/// Drawer entry under भक्ति बोध: a Granth-page style list of PDFs to open.
class GranthPdfsPage extends StatefulWidget {
  const GranthPdfsPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GranthPdfsPage()));

  @override
  State<GranthPdfsPage> createState() => _GranthPdfsPageState();
}

/// Admin `bhakti_bodh.granth_pdfs` when set; otherwise catalog granths that already have a PDF URL.
List<GranthPdfCfg> granthPdfItems() {
  final cfg = ContentManifest.I.granthPdfs();
  if (cfg.isNotEmpty) return cfg;
  final out = <GranthPdfCfg>[];
  for (final g in CatalogStore.I.granths) {
    final u = g.granthUrl.trim();
    if (u.startsWith('https://')) {
      out.add(GranthPdfCfg(id: g.id, title: g.title, url: u, author: g.author, description: g.description));
    }
  }
  return out;
}

class _GranthPdfsPageState extends State<GranthPdfsPage> {
  final Map<String, double> _progress = {};
  String _q = '';

  Future<void> _open(GranthPdfCfg g) async {
    if (_progress.containsKey(g.id)) return;
    final fileName = _fileName(g);
    final f = File('${Store.I.root.path}/ebooks/granth-pdfs/$fileName');
    if (!f.existsSync()) {
      setState(() => _progress[g.id] = 0);
      final part = File('${f.path}.part');
      try {
        f.parent.createSync(recursive: true);
        await Dio().download(g.url, part.path, onReceiveProgress: (n, total) {
          if (mounted && total > 0) setState(() => _progress[g.id] = n / total);
        });
        await part.rename(f.path);
      } catch (_) {
        try {
          if (part.existsSync()) part.deleteSync();
        } catch (_) {}
        Toast.show('PDF डाउनलोड नहीं हो पाई — इंटरनेट देखें');
        if (mounted) setState(() => _progress.remove(g.id));
        return;
      }
      if (mounted) setState(() => _progress.remove(g.id));
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EbookReaderPage(
        key: ValueKey('ebook-reader-$fileName'),
        book: GurujiBook(g.title, fileName, remoteUrl: g.url, coverUrl: g.cover.isEmpty ? null : g.cover),
        pdfPath: f.path,
        playOpen: true,
      ),
    ));
  }

  String _fileName(GranthPdfCfg g) {
    final segs = Uri.tryParse(g.url)?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const <String>[];
    final last = segs.isEmpty ? '${g.id}.pdf' : segs.last;
    return last.toLowerCase().endsWith('.pdf') ? last : '${g.id}.pdf';
  }

  @override
  Widget build(BuildContext context) {
    final all = granthPdfItems();
    final q = _q.trim();
    final items = q.isEmpty
        ? all
        : all.where((g) => '${g.title} ${g.author} ${g.description}'.toLowerCase().contains(q.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: GColors.cream,
      appBar: AppBar(
        backgroundColor: GColors.maroon,
        foregroundColor: GColors.goldLight,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ग्रंथों की PDF', style: GText.display(size: 21, color: GColors.goldLight)),
          Text('पवित्र ग्रंथ · PDF खोलें', style: GText.sans(size: 12, color: GColors.cream.withValues(alpha: 0.8))),
        ]),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const ValueKey('granth-pdfs-search'),
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: 'ग्रंथ खोजें',
              prefixIcon: const Icon(Icons.search, color: GColors.muted),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: GColors.creamDark)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: GColors.creamDark)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(child: Text(all.isEmpty ? 'कोई ग्रंथ PDF नहीं' : 'कोई परिणाम नहीं', style: GText.sans(size: 15, color: GColors.muted)))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, i) => _PdfCard(
                    key: ValueKey('granth-pdf-${items[i].id}'),
                    item: items[i],
                    index: i + 1,
                    total: items.length,
                    progress: _progress[items[i].id],
                    onOpen: () => _open(items[i]),
                  ),
                ),
        ),
      ]),
    );
  }
}

class _PdfCard extends StatelessWidget {
  const _PdfCard({super.key, required this.item, required this.index, required this.total, required this.onOpen, this.progress});
  final GranthPdfCfg item;
  final int index, total;
  final VoidCallback onOpen;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return GCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(item.title, style: GText.script(size: 20, color: GColors.maroon)),
        if (item.author.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: GIcon('pen-line', size: 14, color: GColors.saffronDark)),
              const SizedBox(width: 6),
              Flexible(child: Text(item.author, style: GText.sans(size: 13, weight: FontWeight.w700, color: GColors.saffronDark))),
            ]),
          ),
        if (item.description.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(item.description, style: GText.sans(size: 14, color: GColors.muted, height: 1.55))),
        if (item.cover.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(item.cover, height: 140, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.only(top: 12),
          width: double.infinity,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: GColors.creamDark))),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Pill(label: '$index/$total', icon: 'library', minHeight: 42, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), fontSize: 15, weight: FontWeight.w700, iconSize: 16),
            Pill(label: 'Share', icon: 'share-2', onTap: () => FileActions.shareText(item.title, item.url), minHeight: 42, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), fontSize: 15, weight: FontWeight.w700, iconSize: 16),
            if (progress != null)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: SizedBox(width: 88, child: LinearProgressIndicator(value: progress, color: GColors.maroon, backgroundColor: GColors.creamDark)))
            else
              Pill(label: 'PDF खोलें', tone: PillTone.maroon, onTap: onOpen, minHeight: 42, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), fontSize: 15, weight: FontWeight.w700, iconSize: 16),
          ]),
        ),
      ]),
    );
  }
}
