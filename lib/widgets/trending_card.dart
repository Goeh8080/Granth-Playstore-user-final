/// Dec 13 (Goutam): the dashboard "चर्चित" section shows all three — Granths, Topics and Pramaans,
/// each tappable. Topics come from the admin's trending list when set; otherwise (and for Granths
/// / Pramaans) the catalog itself: most-proven Granths and Topics, newest Pramaans.
library;

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/catalog_store.dart';
import '../services/remote_config.dart';
import '../state/router.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'today_card.dart' show trendingTopics;

int _n(Object? v) => int.tryParse('${v ?? ''}') ?? 0;

({List<Granth> granths, List<Topic> topics, List<Praman> pramans}) trendingAll(List<Granth> granths, List<Topic> topics, List<Praman> pramans, List<String> topicIds, {int take = 6}) {
  final g = [...granths]..sort((a, b) => b.pramanCount.compareTo(a.pramanCount));
  var t = trendingTopics(topics, topicIds);
  if (t.isEmpty) t = ([...topics]..sort((a, b) => _n(b.raw['praman_count']).compareTo(_n(a.raw['praman_count'])))).take(take).toList();
  final p = [...pramans]..sort((a, b) => _n(b.id).compareTo(_n(a.id)));
  return (granths: g.where((x) => x.pramanCount > 0).take(take).toList(), topics: t.take(take).toList(), pramans: p.take(take).toList());
}

class TrendingCard extends StatelessWidget {
  const TrendingCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([RemoteConfig.I, CatalogStore.I]),
        builder: (context, _) {
          if (!RemoteConfig.I.trendingEnabled) return const SizedBox.shrink();
          final s = CatalogStore.I;
          final t = trendingAll(s.granths, s.topics, s.pramans, RemoteConfig.I.trendingTopics);
          if (t.granths.isEmpty && t.topics.isEmpty && t.pramans.isEmpty) return const SizedBox.shrink();
          Widget row(String title, String icon, List<(String, String, String)> items, PillTone tone) => items.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      GIcon(icon, size: 15, color: GColors.brown),
                      const SizedBox(width: 6),
                      Text(title, style: GText.sans(size: 13.5, weight: FontWeight.w700, color: GColors.brown)),
                    ]),
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (context, c) => Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final (id, label, link) in items)
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: c.maxWidth),
                            child: Pill(key: ValueKey('trending-${title.hashCode}-$id'), label: label, tone: tone, maxLines: 2, onTap: () => AppNav.I.openLink(link)),
                          ),
                      ]),
                    ),
                  ]),
                );
          return Container(
            key: const ValueKey('dash-trending'),
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: themedSurface(BoxDecoration(color: GColors.paper, borderRadius: BorderRadius.circular(14), border: Border.all(color: GColors.creamDark))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const GIcon('trending-up', size: 18, color: GColors.maroon),
                const SizedBox(width: 8),
                Text('चर्चित', style: GText.sans(size: 16, weight: FontWeight.w800, color: GColors.maroon)),
              ]),
              row('चर्चित ग्रंथ', 'library', [for (final g in t.granths) (g.id, g.title, '#/pramans?granth=${Uri.encodeQueryComponent(g.id)}')], PillTone.maroon),
              row('चर्चित विषय', 'clipboard-list', [for (final x in t.topics) (x.id, x.title, '#/pramans?topic=${Uri.encodeQueryComponent(x.id)}')], PillTone.topic),
              row('चर्चित प्रमाण', 'image', [for (final p in t.pramans) (p.id, p.title, '#/pramans?id=${Uri.encodeQueryComponent(p.id)}')], PillTone.plain),
            ]),
          );
        },
      );
}
