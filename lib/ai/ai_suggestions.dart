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

/// [show_count] distinct random titles from the manifest pool, else [kAiSuggestions].
/// Hidden items are already omitted by the server. Shuffle is always client-side.
List<String> pickAiSuggestions({math.Random? random, List<String>? pool, int? count}) {
  final raw = pool ?? ContentManifest.I.aiSuggestionTitles();
  final seen = <String>{};
  final unique = <String>[];
  for (final t in raw) {
    final s = t.trim();
    if (s.isEmpty || !seen.add(s)) continue;
    unique.add(s);
  }
  final source = unique.isNotEmpty ? unique : List<String>.from(kAiSuggestions);
  final n = resolveAiShowCount(count ?? ContentManifest.I.aiShowCount(), source.length);
  if (n <= 0) return const [];
  final out = List<String>.from(source);
  out.shuffle(random ?? debugAiSuggestionRandom ?? math.Random());
  return out.sublist(0, n);
}
