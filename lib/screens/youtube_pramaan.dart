import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/api.dart';
import '../services/catalog_store.dart';
import '../services/file_actions.dart';
import '../services/search.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// CP11 (Goutam) — YouTube प्रमाण, opened only from the ☰ menu: every praman of the
/// granth.wnmsolutions.com catalog that has a YouTube video, with its thumbnail. A tap plays it
/// in the YouTube app (at the praman's second); Share sends the video + the app's deep link.
List<Praman> youtubePramans(List<Praman> all) => [for (final p in all) if (youtubeId(p.youtubeUrl) != null) p];

String youtubeWatchUrl(Praman p) {
  final id = youtubeId(p.youtubeUrl)!;
  return 'https://www.youtube.com/watch?v=$id${p.youtubeStart > 0 ? '&t=${p.youtubeStart}s' : ''}';
}

String youtubeShareText(Praman p) => '${p.title}\n▶ ${youtubeWatchUrl(p)}\n📖 ग्रंथ प्रबंधन: ${shareLink('praman', p.id)}';

class YoutubePramaanPage extends StatefulWidget {
  const YoutubePramaanPage({super.key});
  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const YoutubePramaanPage()));
  @override
  State<YoutubePramaanPage> createState() => _YoutubePramaanPageState();
}

class _YoutubePramaanPageState extends State<YoutubePramaanPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: GColors.cream,
        appBar: AppBar(
          backgroundColor: GColors.maroon,
          foregroundColor: GColors.goldLight,
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('YouTube प्रमाण', style: GText.display(size: 21, color: GColors.goldLight)),
            Text('छूकर YouTube में देखें', style: GText.sans(size: 12, color: GColors.cream.withValues(alpha: 0.8))),
          ]),
        ),
        body: ListenableBuilder(
          listenable: CatalogStore.I,
          builder: (context, _) {
            final all = youtubePramans(CatalogStore.I.pramans);
            final rows = searchRows(all, _q, CatalogStore.I.pramanDoc);
            return CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: SearchField(placeholder: 'वीडियो खोजें — gita, kabir', onChanged: (v) => setState(() => _q = v)),
                ),
              ),
              if (rows.isEmpty)
                const SliverToBoxAdapter(child: EmptyState(title: 'कोई वीडियो नहीं', body: 'जिन प्रमाणों के साथ YouTube वीडियो है, वे यहाँ दिखेंगे।')),
              SliverList.separated(
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _VideoCard(rows[i])),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ]);
          },
        ),
      );
}

class _VideoCard extends StatelessWidget {
  const _VideoCard(this.p);
  final Praman p;
  @override
  Widget build(BuildContext context) {
    final id = youtubeId(p.youtubeUrl)!;
    void play() => FileActions.openUrl(youtubeWatchUrl(p));
    return GCard(
      key: ValueKey('yt-${p.id}'),
      padding: EdgeInsets.zero,
      clip: true,
      onTap: play,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(fit: StackFit.expand, children: [
            Image.network('https://i.ytimg.com/vi/$id/hqdefault.jpg', fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: GColors.creamDark)),
            Center(
              child: Container(
                width: 62,
                height: 44,
                decoration: BoxDecoration(color: const Color(0xFFFF0000), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.youtubeDesc.trim().isNotEmpty ? p.youtubeDesc.trim() : p.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: GText.sans(size: 15, weight: FontWeight.w700, color: GColors.maroon, height: 1.4)),
                const SizedBox(height: 4),
                Text([if (p.granthTitle.isNotEmpty) p.granthTitle, if (p.topicTitle.isNotEmpty) p.topicTitle].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 12, color: GColors.muted)),
              ]),
            ),
            IconButton(
              key: ValueKey('yt-share-${p.id}'),
              tooltip: 'शेयर',
              onPressed: () => FileActions.shareText(youtubeShareText(p)),
              icon: const GIcon('share-2', size: 18, color: GColors.brown),
            ),
          ]),
        ),
      ]),
    );
  }
}
