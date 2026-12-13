import '../util/io.dart';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../services/admin_media.dart';
import '../services/content_manifest.dart';
import '../services/catalog_store.dart';
import '../services/device_profile.dart';
import '../services/ebook_download.dart';
import '../services/original_pdf.dart';
import '../widgets/in_app_doc.dart' show openOriginalPdf, InAppDocPage;
import '../services/storage.dart';
import '../state/router.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/ebook_reader.dart';
import '../widgets/panel.dart';
import '../widgets/live_panel.dart';
import '../widgets/granth_image.dart' show GranthImage, ShotKind;
import '../state/ui_prefs.dart';
import '../state/places.dart';
import '../models/models.dart';
import 'bhakti_bodh.dart' show GurujiBook;
import '../theme/ios_transitions.dart';

/// Drawer entry under भक्ति बोध: the Original PDF tab. Proper Granth-style cards (cover, title, author,
/// description) with their own 1×1 / 2×2 / 3×3 switch (Store.kOriginalPdfCols, default 3×3), shown inside HomeShell.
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

class _GranthPdfsPageState extends State<GranthPdfsPage> with LivePanel {
  static const _placeKey = 'granth-pdfs-place';
  final Map<String, double> _progress = {};
  final Map<String, CancelToken> _tokens = {};
  late String _q = Places.query(_placeKey);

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
    // Dec 13 root cause: catalog links are archive.org pages (HTML), not PDFs — they open in the
    // archive.org book reader inside the app instead of failing the %PDF check.
    if (!isDirectPdfUrl(g.url)) {
      await openOriginalPdf(context, title: g.title, url: g.url, id: g.id, cover: g.cover.isEmpty ? null : g.cover);
      return;
    }
    final fileName = _fileName(g);
    if (kIsWeb) {
      // Web: the PDF opens straight from the network in the in-page reader (nothing downloaded).
      await Navigator.of(context).push(granthRoute(
        builder: (_) => EbookReaderPage(
          key: ValueKey('ebook-reader-$fileName'),
          book: GurujiBook(g.title, fileName, remoteUrl: g.url, coverUrl: g.cover.isEmpty ? null : g.cover),
          pdfPath: '',
          playOpen: false,
        ),
      ));
      return;
    }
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
        if (err.contains('PDF नहीं')) {
          await Navigator.of(context).push(granthRoute(builder: (_) => InAppDocPage(title: g.title, url: g.url)));
        } else if (err != kEbookDownloadCancelled) {
          Toast.show(err);
        }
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
    final cols = UiPrefs.I.originalPdfCols;
    final dx = panelDx();
    final byId = {for (final g in CatalogStore.I.granths) g.id: g};
    final grid = GridSwitch(options: const [1, 2, 3], value: cols, onChanged: (v) => UiPrefs.I.setCols(Store.kOriginalPdfCols, v));
    final search = SearchField(
      placeholder: 'ग्रंथ खोजें',
      initial: _q,
      onChanged: (v) {
        Places.setQuery(_placeKey, v);
        setState(() => _q = v);
      },
    );
    return SliverMainAxisGroup(slivers: [
      StickyHeader(
        child: Entry(
          index: 0,
          dx: dx,
          child: PageHeader(
            tone: Tone.maroon,
            icon: 'book-open',
            title: 'ग्रंथों की PDF',
            subtitle: 'पवित्र ग्रंथ · PDF खोलें',
            titleOneLine: true,
            tools: Tools(grid: grid, search: search),
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 18)),
      if (items.isEmpty)
        SliverToBoxAdapter(child: Center(child: Padding(padding: const EdgeInsets.only(top: 32), child: Text(all.isEmpty ? 'कोई ग्रंथ PDF नहीं' : 'कोई परिणाम नहीं', style: GText.sans(size: 15, color: GColors.muted)))))
      else
        // Keyed by the column count: switching 1×1 / 2×2 / 3×3 re-lays out the grid.
        KeyedSubtree(
          key: ValueKey('granth-pdfs-grid-$cols'),
          child: gridSliver(
            count: items.length,
            cols: cols,
            gap: cols == 1 ? 14 : (cols == 2 ? 10 : 8),
            item: (context, i) => GranthPdfCard(
              key: ValueKey('granth-pdf-${items[i].id}'),
              item: items[i],
              granth: byId[items[i].id],
              cols: cols,
              progress: _progress[items[i].id],
              onOpen: () => _open(items[i]),
              onCancel: () => _cancelDownload(items[i].id),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ]);
  }
}

/// One Original PDF card, built like the Granth tab's card ([GranthCard]): script title, author,
/// description, cover and a button row; sized for 1×1 / 2×2 / 3×3.
class GranthPdfCard extends StatelessWidget {
  const GranthPdfCard({super.key, required this.item, required this.onOpen, required this.cols, this.granth, this.progress, this.onCancel});
  final GranthPdfCfg item;
  final Granth? granth;
  final int cols;
  final VoidCallback onOpen;
  final VoidCallback? onCancel;
  final double? progress;

  Widget _cover() {
    final hasCatalogCover = granth != null && granth!.imagePath.isNotEmpty;
    if (item.cover.isEmpty && hasCatalogCover) {
      return GranthImage(path: granth!.imagePath, kind: ShotKind.cover);
    }
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(color: GColors.creamDark, border: Border.all(color: GColors.creamDark), borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: item.cover.isNotEmpty
          ? Image.network(item.cover, width: double.infinity, fit: BoxFit.contain, alignment: Alignment.center, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => _coverFallback())
          : _coverFallback(),
    );
  }

  Widget _coverFallback() => const SizedBox(
        height: 120,
        width: double.infinity,
        child: ColoredBox(color: Color(0xFFF5E6C8), child: Center(child: GIcon('book-open', size: 28, color: GColors.maroon))),
      );

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final gap = cols == 1 ? 14.0 : (cols == 2 ? 10.0 : 8.0);
    final inner = (screen - 32 - gap * (cols - 1)) / cols - (cols == 1 ? 32 : 20) - 2;
    final tiny = inner <= 155;
    final titleSize = tiny ? 12.0 : (cols == 1 ? 18.0 : (cols == 2 ? 15.0 : 13.0));
    final authorSize = cols == 1 ? 13.0 : 12.0;
    final (pillH, pillPad, pillFont) = tiny
        ? (34.0, const EdgeInsets.symmetric(horizontal: 8, vertical: 7), 12.0)
        : cols == 3
            ? (36.0, const EdgeInsets.symmetric(horizontal: 9, vertical: 8), 13.0)
            : (42.0, const EdgeInsets.symmetric(horizontal: 14, vertical: 10), 15.0);
    final desc = item.description.isNotEmpty ? item.description : (granth?.description ?? '');
    return GCard(
      padding: EdgeInsets.all(cols == 1 ? 16 : 10),
      clip: true,
      onTap: onOpen,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(item.title, maxLines: tiny ? 4 : null, overflow: tiny ? TextOverflow.ellipsis : null, style: GText.script(size: titleSize, color: GColors.maroon)),
        if (item.author.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: GIcon('pen-line', size: 14, color: GColors.saffronDark)),
              const SizedBox(width: 6),
              Flexible(child: Text(item.author, maxLines: tiny ? 2 : null, overflow: tiny ? TextOverflow.ellipsis : null, style: GText.sans(size: authorSize, weight: FontWeight.w700, color: GColors.saffronDark))),
            ]),
          ),
        if (desc.isNotEmpty && cols < 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(desc, maxLines: cols == 2 ? 4 : null, overflow: cols == 2 ? TextOverflow.ellipsis : null, style: GText.sans(size: 14, color: GColors.muted, height: 1.55)),
          ),
        _cover(),
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.only(top: 12),
          width: double.infinity,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: GColors.creamDark))),
          child: progress != null
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  LinearProgressIndicator(value: progress == 0 ? null : progress, color: GColors.maroon, backgroundColor: GColors.creamDark, minHeight: 4),
                  TextButton(
                    key: ValueKey('granth-pdf-cancel-${item.id}'),
                    onPressed: onCancel,
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    child: Text('रद्द करें', style: GText.sans(size: 11, weight: FontWeight.w800, color: GColors.maroon)),
                  ),
                ])
              : Wrap(spacing: 8, runSpacing: 8, children: [
                  Pill(label: 'PDF खोलें', tone: PillTone.maroon, onTap: onOpen, minHeight: pillH, padding: pillPad, fontSize: pillFont, weight: FontWeight.w700, iconSize: 16),
                ]),
        ),
      ]),
    );
  }
}
