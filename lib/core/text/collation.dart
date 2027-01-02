// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3488 -- names sort the way a French, German, Spanish or Italian reader
// expects: `Émile` beside `Emil`, `Über` beside `Uber`, `Ñ` beside `N`, case
// ignored, the order total so a list does not jitter. Dart's `compareTo` is
// UTF-16 code-unit order and puts every accented initial after `Z`.
//
// The fold covers the letters of Latin-1 and Latin Extended-A that stand
// for a plain one, also written as a plain letter with a separate accent
// mark; a character outside it keeps its own code point. The server folds
// the same way (`public.fold_for_search`): both read the same test words
// (`supabase/tests/database/search_without_accents.sql`).

import 'package:meta/meta.dart';

/// The lower-case letters folded to their plain Latin form.
const Map<String, String> _fold = {
  'ß': 'ss',
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'æ': 'ae',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ð': 'd',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'þ': 'th',
  'ÿ': 'y',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ć': 'c',
  'ĉ': 'c',
  'ċ': 'c',
  'č': 'c',
  'ď': 'd',
  'đ': 'd',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ĝ': 'g',
  'ğ': 'g',
  'ġ': 'g',
  'ģ': 'g',
  'ĥ': 'h',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l',
  'ļ': 'l',
  'ľ': 'l',
  'ł': 'l',
  'ń': 'n',
  'ņ': 'n',
  'ň': 'n',
  'ŉ': 'n',
  'ŋ': 'n',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'œ': 'oe',
  'ŕ': 'r',
  'ŗ': 'r',
  'ř': 'r',
  'ś': 's',
  'ŝ': 's',
  'ş': 's',
  'š': 's',
  'ţ': 't',
  'ť': 't',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ŵ': 'w',
  'ŷ': 'y',
  'ź': 'z',
  'ż': 'z',
  'ž': 'z',
};

/// The letters of [_fold] by their code point, which is how a text is walked.
final Map<int, String> _foldOf = {for (final MapEntry(:key, :value) in _fold.entries) key.runes.single: value};

/// Whether [rune] is an accent mark that stands apart from its letter, as some computers and files write `é`.
bool _isAccentMark(int rune) => rune >= 0x300 && rune <= 0x36F;

/// [name] lower-cased with its diacritics (and `ß`, `œ`, `æ`) folded away:
/// what a search compares, so `Zurich` finds `Zürich`.
String foldForSearch(String name) {
  final lower = name.toLowerCase();
  // most texts hold plain letters only: there is nothing to fold
  if (lower.codeUnits.every((unit) => unit < 0x80)) return lower;
  final out = StringBuffer();
  for (final rune in lower.runes) {
    if (_isAccentMark(rune)) continue;
    final folded = _foldOf[rune];
    folded == null ? out.writeCharCode(rune) : out.write(folded);
  }
  // accent marks alone stay: an empty search would find everything
  return out.isEmpty ? lower : out.toString();
}

/// A name folded once and kept beside what was written, so that a long list
/// is sorted without folding a name again for every comparison.
@immutable
class FoldedName implements Comparable<FoldedName> {
  /// Folds [written].
  FoldedName(this.written) : folded = foldForSearch(written);

  /// The name as a person wrote it.
  final String written;

  /// The name as a search and a sort compare it.
  final String folded;

  /// By the folded form, then by the raw strings, so equal folds (`Uber`,
  /// `Über`) still have one fixed order.
  @override
  int compareTo(FoldedName other) {
    final order = folded.compareTo(other.folded);
    return order != 0 ? order : written.compareTo(other.written);
  }
}

/// Orders two names as [FoldedName] does.
int compareNames(String a, String b) => FoldedName(a).compareTo(FoldedName(b));

/// Orders two names as a person reads them: numbers by their value ("2" before "10"), the rest as [compareNames].
int compareNatural(String a, String b) {
  final parts = RegExp(r'\d+|\D+');
  final x = parts.allMatches(FoldedName(a).folded).map((m) => m[0]!).toList();
  final y = parts.allMatches(FoldedName(b).folded).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final nx = int.tryParse(x[i]);
    final ny = int.tryParse(y[i]);
    final c = nx != null && ny != null ? nx.compareTo(ny) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  final length = x.length.compareTo(y.length);
  return length != 0 ? length : compareNames(a, b);
}
