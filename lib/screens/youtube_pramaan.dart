import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/api.dart';
import '../services/catalog_store.dart';
import '../services/file_actions.dart';
import '../services/search.dart';
import '../state/router.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/youtube_player_box.dart';
import '../theme/ios_transitions.dart';

/// CP11 — YouTube प्रमाण from the ☰ menu: every catalog praman whose `youtube_url`
/// is set (same rule as granth.wnmsolutions.com `is_youtube=1`), in catalog order.
/// A tap plays the video inside the app (start time + fullscreen). If embedding is
/// blocked, "YouTube में खोलें" opens the YouTube app.
List<Praman> youtubePramans(List<Praman> all) => [for (final p in all) if (p.youtubeUrl.trim().isNotEmpty) p];

int youtubeStartOf(Praman p) => youtubeStartSeconds(p.youtubeUrl, p.youtubeStart);

String youtubeWatchUrl(Praman p) {
  final id = youtubeId(p.youtubeUrl);
  final start = youtubeStartOf(p);
  if (id == null) {
    final t = p.youtubeUrl.trim();
    return t.startsWith('http') ? t : 'https://www.youtube.com/watch?v=$t';
  }
  return 'https://www.youtube.com/watch?v=$id${start > 0 ? '&t=${start}s' : ''}';
}

String youtubeShareText(Praman p) => '${p.title}\n▶ ${youtubeWatchUrl(p)}\n📖 ग्रंथ प्रबंधन: ${shareLink('praman', p.id)}';

class YoutubePramaanPage extends StatefulWidget {
  const YoutubePramaanPage({super.key});
  static Future<void> open(BuildContext context) => Navigator.of(context).push(granthRoute(builder: (_) => const YoutubePramaanPage()));
  @override
  State<YoutubePramaanPage> createState() => _YoutubePramaanPageState();
}

class _YoutubePramaanPageState extends State<YoutubePramaanPage> {
  String _q = '';
  String? _playing;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: GColors.cream,
        appBar: AppBar(
          backgroundColor: GColors.maroon,
          foregroundColor: GColors.goldLight,
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('YouTube प्रमाण', style: GText.display(size: 21, color: GColors.goldLight)),
            Text('ऐप में देखें', style: GText.sans(size: 12, color: GColors.cream.withValues(alpha: 0.8))),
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
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _VideoCard(rows[i], playing: _playing == rows[i].id, onPlay: () => setState(() => _playing = rows[i].id)),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ]);
          },
        ),
      );
}

class _VideoCard extends StatelessWidget {
  const _VideoCard(this.p, {required this.playing, required this.onPlay});
  final Praman p;
  final bool playing;
  final VoidCallback onPlay;
  @override
  Widget build(BuildContext context) {
    final id = youtubeId(p.youtubeUrl);
    final start = youtubeStartOf(p);
    final watch = youtubeWatchUrl(p);
    return GCard(
      key: ValueKey('yt-${p.id}'),
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (playing && id != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 0),
            child: YoutubePlayerBox(key: ValueKey('yt-player-${p.id}'), videoId: id, start: start, watchUrl: watch),
          )
        else
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Material(
              color: GColors.creamDark,
              child: InkWell(
                key: ValueKey('yt-play-${p.id}'),
                onTap: id != null
                    ? onPlay
                    : () => FileActions.openUrl(watch),
                child: Stack(fit: StackFit.expand, children: [
                  if (id != null) Image.network('https://i.ytimg.com/vi/$id/hqdefault.jpg', fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: GColors.creamDark)),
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
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.youtubeDesc.trim().isNotEmpty ? p.youtubeDesc.trim() : p.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: GText.sans(size: 15, weight: FontWeight.w700, color: GColors.maroon, height: 1.4)),
                const SizedBox(height: 4),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  if (p.granthTitle.isNotEmpty)
                    GestureDetector(
                      key: ValueKey('yt-granth-${p.id}'),
                      onTap: p.granthId.isEmpty
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              AppNav.I.go('#/pramans?granth=${p.granthId}');
                            },
                      child: Text(p.granthTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 12, color: GColors.maroon, weight: FontWeight.w600)),
                    ),
                  if (p.topicTitle.isNotEmpty)
                    GestureDetector(
                      key: ValueKey('yt-topic-${p.id}'),
                      onTap: p.topicId.isEmpty
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              AppNav.I.go('#/pramans?topic=${p.topicId}');
                            },
                      child: Text(p.topicTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 12, color: GColors.muted)),
                    ),
                ]),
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
