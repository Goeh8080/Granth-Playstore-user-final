import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../services/admin_media.dart';
import '../services/content_manifest.dart';
import '../services/catalog_store.dart';
import '../services/device_profile.dart';
import '../services/ebook_download.dart';
import '../services/storage.dart';
import '../state/router.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/ebook_reader.dart';
import '../widgets/granth_image.dart' show displayDecodeWidth;
import '../widgets/panel.dart';
import 'bhakti_bodh.dart' show GurujiBook;
import '../theme/ios_transitions.dart';

/// Drawer entry under भक्ति बोध: a 3×3 grid of framed Granth PDF covers, shown inside HomeShell.
class GranthPdfsPage extends StatefulWidget {
  const GranthPdfsPage({super.key});

  static void open([BuildContext? context]) => AppNav.I.go('#/granth-pdfs');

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
  final Map<String, CancelToken> _tokens = {};
  String _q = '';

  void _cancelDownload(String id) {
    final t = _tokens.remove(id);
    if (t != null && !t.isCancelled) t.cancel('user');
  }

  @override
  void dispose() {
    for (final t in _tokens.values) {
      if (!t.isCancelled) t.cancel('user');
    }
    _tokens.clear();
    super.dispose();
  }

  Future<void> _open(GranthPdfCfg g) async {
    if (_progress.containsKey(g.id)) return;
    final fileName = _fileName(g);
    final f = File('${Store.I.root.path}/ebooks/granth-pdfs/$fileName');
    if (!f.existsSync()) {
      final token = CancelToken();
      _tokens[g.id] = token;
      setState(() => _progress[g.id] = 0);
      final err = await downloadEbookPdf(url: g.url, dest: f, cancelToken: token, onProgress: (p) {
        if (mounted) setState(() => _progress[g.id] = p);
      });
      _tokens.remove(g.id);
      if (!mounted) return;
      setState(() => _progress.remove(g.id));
      if (err != null) {
        if (err != kEbookDownloadCancelled) Toast.show(err);
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(granthRoute(
      builder: (_) => EbookReaderPage(
        key: ValueKey('ebook-reader-$fileName'),
        book: GurujiBook(g.title, fileName, remoteUrl: g.url, coverUrl: g.cover.isEmpty ? null : g.cover),
        pdfPath: f.path,
        playOpen: !DeviceProfile.I.small,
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
    return SliverMainAxisGroup(slivers: [
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: PageHeader(tone: Tone.maroon, icon: 'book-open', title: 'ग्रंथों की PDF', subtitle: 'पवित्र ग्रंथ · PDF खोलें'),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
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
      ),
      if (items.isEmpty)
        SliverToBoxAdapter(child: Center(child: Padding(padding: const EdgeInsets.only(top: 32), child: Text(all.isEmpty ? 'कोई ग्रंथ PDF नहीं' : 'कोई परिणाम नहीं', style: GText.sans(size: 15, color: GColors.muted)))))
      else
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: 0.52),
          delegate: SliverChildBuilderDelegate(
            (context, i) => _PdfTile(
              key: ValueKey('granth-pdf-${items[i].id}'),
              item: items[i],
              progress: _progress[items[i].id],
              onOpen: () => _open(items[i]),
              onCancel: () => _cancelDownload(items[i].id),
            ),
            childCount: items.length,
          ),
        ),
    ]);
  }
}

class _PdfTile extends StatelessWidget {
  const _PdfTile({super.key, required this.item, required this.onOpen, this.progress, this.onCancel});
  final GranthPdfCfg item;
  final VoidCallback onOpen;
  final VoidCallback? onCancel;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final cw = displayDecodeWidth(context, 140);
    final cover = item.cover.isNotEmpty
        ? ColoredBox(color: const Color(0xFFF5E6C8), child: Image.network(item.cover, fit: BoxFit.contain, alignment: Alignment.center, cacheWidth: cw, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => _coverFallback()))
        : _coverFallback();
    return GCard(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: GColors.gold, width: 2),
              boxShadow: [BoxShadow(color: GColors.brown.withValues(alpha: 0.16), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(6), child: cover),
          ),
        ),
        const SizedBox(height: 6),
        Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: GText.sans(size: 12, weight: FontWeight.w800, color: GColors.maroon, height: 1.2)),
        if (item.author.isNotEmpty)
          Text(item.author, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: GText.sans(size: 10, color: GColors.saffronDark)),
        const SizedBox(height: 4),
        if (progress != null) ...[
          LinearProgressIndicator(value: progress == 0 ? null : progress, color: GColors.maroon, backgroundColor: GColors.creamDark, minHeight: 4),
          TextButton(
            key: ValueKey('granth-pdf-cancel-${item.id}'),
            onPressed: onCancel,
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            child: Text('रद्द करें', style: GText.sans(size: 11, weight: FontWeight.w800, color: GColors.maroon)),
          ),
        ] else
          Pill(label: 'PDF खोलें', tone: PillTone.maroon, onTap: onOpen, minHeight: 32, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6), fontSize: 11, weight: FontWeight.w700, iconSize: 12),
      ]),
    );
  }

  Widget _coverFallback() => const ColoredBox(
        color: Color(0xFFF5E6C8),
        child: Center(child: GIcon('book-open', size: 28, color: GColors.maroon)),
      );
}
