// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1659 — searching templates by what they DO: the person's words mapped onto capabilities through a vocabulary
// (labels in five languages, curated synonyms, the ids themselves), a "did you mean" for an unknown word, and the
// ranking of templates whose INSPECTED configuration satisfies the query. #4746 -- apart from the capability
// catalog (template_capabilities.dart). Pure Dart.
import '../../../core/text/collation.dart';
import 'template_capabilities.dart';
import 'template_inspection.dart';

// ── words → capabilities ─────────────────────────────────────────────

const _fold = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'ç': 'c', 'è': 'e', 'é': 'e',
  'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ò': 'o',
  'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ß': 'ss', 'œ': 'oe', 'æ': 'ae',
};

/// Lower case, accents folded, punctuation to spaces, spaces collapsed.
String normalizeSearch(String raw) {
  final lower = raw.toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    b.write(_fold[ch] ?? ch);
  }
  return b
      .toString()
      .replaceAll(RegExp(r"[^a-z0-9._ ]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Capability ids a search vocabulary knows words for: localized labels
/// (from the app's own ARB, supplied by the caller) plus the synonyms
/// above, in every locale — someone typing German in a French app still
/// finds what they mean.
class CapabilityVocabulary {
  CapabilityVocabulary(Map<String, List<String>> labels) {
    void add(String id, String phrase) {
      final n = normalizeSearch(phrase);
      if (n.isNotEmpty) _phrases.add((id: id, phrase: n));
    }
    for (final c in capabilityCatalog) {
      add(c.id, c.id);
      for (final list in c.synonyms.values) {
        for (final p in list) {
          add(c.id, p);
        }
      }
    }
    for (final entry in labels.entries) {
      for (final p in entry.value) {
        add(entry.key, p);
      }
    }
    // Longest phrases first: "two approvals for refunds" before "two approvals".
    // Ties break by id: List.sort is not stable, so without it the owner
    // of a phrase two capabilities share ("carnets") changed whenever a
    // feature was added to the registry (#1918).
    _phrases.sort((a, b) {
      final byLength = b.phrase.length.compareTo(a.phrase.length);
      return byLength != 0 ? byLength : a.id.compareTo(b.id);
    });
  }

  final List<({String id, String phrase})> _phrases = [];

  /// What [query] asks for: the capabilities whose phrases it contains,
  /// longest first, a phrase consumed once. The rest are free words.
  ({List<String> capabilities, List<String> freeWords}) parse(String query) {
    var rest = ' ${normalizeSearch(query)} ';
    final ids = <String>[];
    for (final p in _phrases) {
      final needle = ' ${p.phrase} ';
      if (rest.contains(needle)) {
        if (!ids.contains(p.id)) ids.add(p.id);
        rest = rest.replaceAll(needle, ' ');
      }
    }
    final free = rest.split(' ').where((w) => w.isNotEmpty).toList();
    return (capabilities: ids, freeWords: free);
  }

  /// The nearest known phrase to an unrecognised [word], for a "did you
  /// mean" line. Never applied to the query by itself.
  String? suggest(String word) {
    final w = normalizeSearch(word);
    if (w.length < 4) return null;
    String? best;
    var bestDistance = 3;
    for (final p in _phrases) {
      for (final token in p.phrase.split(' ')) {
        if (token.length < 4) continue;
        final d = _levenshtein(w, token, bestDistance);
        if (d < bestDistance && d > 0) {
          bestDistance = d;
          best = token;
        }
      }
    }
    return best;
  }
}

int _levenshtein(String a, String b, int cap) {
  if ((a.length - b.length).abs() >= cap) return cap;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

// ── search ───────────────────────────────────────────────────────────

/// A search: required (AND), preferred (ranking only), excluded, and the
/// free words matched against the template's own name and description.
class CapabilityQuery {
  const CapabilityQuery({
    this.required = const [],
    this.preferred = const [],
    this.excluded = const [],
    this.freeWords = const [],
  });

  final List<String> required, preferred, excluded, freeWords;

  /// A capability both required and excluded can match nothing.
  List<String> get contradictions =>
      required.where(excluded.contains).toList();
}

class TemplateMatch {
  const TemplateMatch({
    required this.inspection,
    required this.evidence,
    required this.unmet,
    required this.score,
  });

  final TemplateInspection inspection;

  /// Every capability the query named, and what this template says.
  final Map<String, CapabilityEvidence> evidence;

  /// Required capabilities this template does not satisfy — with their
  /// state, so "disabled" and "unspecified" read differently.
  final List<String> unmet;
  final int score;

  bool get satisfiesAll => unmet.isEmpty;
}

/// Each template against [query]. Templates failing a requirement or
/// satisfying an exclusion are dropped; the rest are ranked by preferred
/// capabilities, then free-word hits, then name and id for stability.
List<TemplateMatch> matchTemplates(
    Iterable<TemplateInspection> inspections, CapabilityQuery query) {
  if (query.contradictions.isNotEmpty) return const [];
  final named = {...query.required, ...query.preferred, ...query.excluded};
  final out = <TemplateMatch>[];
  for (final inspection in inspections) {
    final facts = TemplateFacts(inspection);
    final evidence = <String, CapabilityEvidence>{
      for (final id in named)
        id: capabilityOf(id)?.evaluate(facts) ??
            const CapabilityEvidence(CapabilityState.unknown),
    };
    final unmet = [for (final id in query.required) if (!evidence[id]!.state.satisfies) id];
    if (unmet.isNotEmpty) continue;
    if (query.excluded.any((id) => evidence[id]!.state.satisfies)) continue;
    final text = normalizeSearch('${inspection.name} ${inspection.description}');
    final words = query.freeWords.where(text.contains).length;
    if (query.freeWords.isNotEmpty && words == 0 && query.required.isEmpty &&
        query.preferred.isEmpty) {
      continue;
    }
    final preferred = query.preferred.where((id) => evidence[id]!.state.satisfies).length;
    out.add(TemplateMatch(
      inspection: inspection,
      evidence: evidence,
      unmet: unmet,
      score: preferred * 10 + words,
    ));
  }
  out.sort((a, b) {
    final s = b.score.compareTo(a.score); if (s != 0) return s;
    final n = compareNames(a.inspection.name, b.inspection.name);
    return n != 0 ? n : a.inspection.templateId.compareTo(b.inspection.templateId);
  });
  return out;
}
