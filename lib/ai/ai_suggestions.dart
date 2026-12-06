import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../services/content_manifest.dart';

/// Bundled suggestions on the empty chat (used when the manifest section is
/// missing, empty, or not yet cached — including offline).
const List<String> kAiSuggestions = [
  'गीता में कर्म योग क्या है?',
  'श्राद्ध के बारे में ग्रंथ क्या कहते हैं?',
  'मूर्ति पूजा पर क्या प्रमाण हैं?',
  'सतलोक क्या है?',
  'पुनर्जन्म से मुक्ति कैसे मिलती है?',
];

/// Override the RNG in tests (reset in tearDown).
@visibleForTesting
math.Random? debugAiSuggestionRandom;

/// How many chips to show: [settings.show_count], or 5 when missing / invalid.
int resolveAiShowCount(int? raw, int poolLength) {
  final n = (raw == null || raw < 1) ? 5 : raw;
  if (poolLength <= 0) return 0;
  return n > poolLength ? poolLength : n;
}

/// One suggestion chip: a stable [id] (never the question text) and its title.
class AiSuggestion {
  const AiSuggestion({required this.id, required this.title});
  final String id;
  final String title;
}

/// [show_count] distinct random titles from the manifest pool, else [kAiSuggestions].
/// Hidden items are already omitted by the server. Shuffle is always client-side.
List<String> pickAiSuggestions({math.Random? random, List<String>? pool, int? count}) =>
    [for (final s in pickAiSuggestionItems(random: random, count: count, titles: pool)) s.title];

/// Same pick as [pickAiSuggestions], with a `suggestion_id` for analytics.
List<AiSuggestion> pickAiSuggestionItems({math.Random? random, List<String>? titles, int? count}) {
  final items = ContentManifest.I.current.aiSuggestionItems;
  final fromManifest = <AiSuggestion>[];
  final seen = <String>{};
  if (titles == null) {
    for (final e in items) {
      final title = e.title.trim();
      if (title.isEmpty || !seen.add(title)) continue;
      final id = e.id.trim().isNotEmpty ? e.id.trim() : 's${fromManifest.length + 1}';
      fromManifest.add(AiSuggestion(id: id, title: title));
    }
  } else {
    for (final t in titles) {
      final title = t.trim();
      if (title.isEmpty || !seen.add(title)) continue;
      fromManifest.add(AiSuggestion(id: 's${fromManifest.length + 1}', title: title));
    }
  }
  final source = fromManifest.isNotEmpty
      ? fromManifest
      : [for (var i = 0; i < kAiSuggestions.length; i++) AiSuggestion(id: 's${i + 1}', title: kAiSuggestions[i])];
  final n = resolveAiShowCount(count ?? ContentManifest.I.aiShowCount(), source.length);
  if (n <= 0) return const [];
  final out = List<AiSuggestion>.from(source);
  out.shuffle(random ?? debugAiSuggestionRandom ?? math.Random());
  return out.sublist(0, n);
}
