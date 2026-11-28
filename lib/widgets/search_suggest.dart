import '../models/models.dart';
import '../services/catalog_store.dart';
import '../services/search.dart';
import '../state/router.dart';
import 'common.dart';
import '../services/order.dart';

/// CP5 (Goutam, refs 1–3 in /home/box/work/refs/search): what the search bar's tap-open list
/// shows on each tab. Empty query = every row in the tab's own order; typing narrows it with
/// the same (Hinglish-aware) search as the grid. At most [kSuggestMax] rows.
const kSuggestMax = 300;

List<T> _ordered<T>(List<T> all, String q, SearchDoc Function(T) doc, String Function(T) position) {
  if (q.trim().isNotEmpty) return searchRows(all, q, doc);
  final rows = [...all];
  stableSort(rows, (a, b) => numericCompare(position(a), position(b)));
  return rows;
}

String _oneLine(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

List<SearchSuggestion> topicSuggestions(String q) => [
      for (final t in _ordered(CatalogStore.I.topics, q, CatalogStore.I.topicDoc, (t) => t.position).take(kSuggestMax))
        SearchSuggestion(
          id: 'topic-${t.id}',
          title: _oneLine(t.title),
          description: _oneLine(t.description == t.title ? '' : t.description),
          onOpen: () => AppNav.I.go('#/pramans?topic=${t.id}'),
        ),
    ];

/// Granths: the publisher / author line under each name, like ref 3.
List<SearchSuggestion> granthSuggestions(String q) => [
      for (final g in _ordered(CatalogStore.I.granths, q, CatalogStore.I.granthDoc, (g) => g.position).take(kSuggestMax))
        SearchSuggestion(
          id: 'granth-${g.id}',
          title: _oneLine(g.title),
          description: _oneLine([if (g.description.trim().isNotEmpty && g.description != g.title) g.description, if (g.author.isNotEmpty) g.author].join(' · ')),
          onOpen: () => AppNav.I.go('#/pramans?granth=${g.id}'),
        ),
    ];

/// Pramans of the open list ([pool]), each with its granth / topic underneath.
List<SearchSuggestion> pramanSuggestions(String q, List<Praman> pool) => [
      for (final p in (q.trim().isEmpty ? pool : searchRows(pool, q, CatalogStore.I.pramanDoc)).take(kSuggestMax))
        SearchSuggestion(
          id: 'praman-${p.id}',
          title: _oneLine(p.title.isEmpty ? p.description : p.title),
          description: _oneLine([if (p.granthTitle.isNotEmpty) p.granthTitle, if (p.topicTitle.isNotEmpty) p.topicTitle].join(' · ')),
          onOpen: () => AppNav.I.openLink('#/pramans?id=${Uri.encodeComponent(p.id)}'),
        ),
    ];
