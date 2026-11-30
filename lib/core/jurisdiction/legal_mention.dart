// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- the mention an invoice prints for a legal form of the country's list and its share capital, and what a
// mention typed before the list existed says, read against that list. Pure: no invoice model, no clock, no catalogue.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// The mention an invoice prints for [entry] and its share capital.
///
/// [capitalTemplate] is the seller's-language phrase with `{form}` and `{amount}` placeholders
/// (`{form} au capital de {amount}`); [amount] is the capital already formatted in the business's currency.
/// A form that takes no capital, or no capital given, prints the abbreviation alone.
String composeLegalMention(
  LegalFormEntry entry, {
  required String capitalTemplate,
  String amount = '',
}) {
  if (!entry.takesCapital || amount.isEmpty) return entry.abbreviation;
  return capitalTemplate.replaceAll('{form}', entry.abbreviation).replaceAll('{amount}', amount);
}

/// What today's free-text mention says, read against a country's list: the entry it starts with and the capital the
/// text states, in minor units of the text's own digits (`7 500 €` -> 750000), or null when it states none.
typedef LegacyLegalForm = ({LegalFormEntry entry, int? capitalMinor});

final _digits = RegExp(r'(\d[\d\s.,  ]*\d|\d)');

/// The entry a legacy mention starts with (its abbreviation, any case, followed by a break), and the capital it
/// states; null when the text starts with no listed abbreviation. Never applied silently: the editor suggests it.
LegacyLegalForm? classifyLegacyLegalForm(String text, List<LegalFormEntry> entries) {
  final t = text.trim();
  if (t.isEmpty) return null;
  LegalFormEntry? best;
  for (final e in entries) {
    final a = e.abbreviation;
    if (t.length < a.length || t.substring(0, a.length).toLowerCase() != a.toLowerCase()) continue;
    final rest = t.substring(a.length);
    if (rest.isNotEmpty && RegExp(r'^[\p{L}\p{N}]', unicode: true).hasMatch(rest)) continue;
    if (best == null || a.length > best.abbreviation.length) best = e;
  }
  if (best == null) return null;
  return (entry: best, capitalMinor: best.takesCapital ? _capitalIn(t.substring(best.abbreviation.length)) : null);
}

/// The first amount in [rest], read as whole units and a decimal part of at most two digits.
int? _capitalIn(String rest) {
  final m = _digits.firstMatch(rest);
  if (m == null) return null;
  final raw = m.group(0)!.replaceAll(RegExp(r'[\s  ]'), '');
  final sep = RegExp(r'[.,]').allMatches(raw).toList();
  if (sep.isEmpty) return int.tryParse(raw)! * 100;
  final last = sep.last.start;
  final tail = raw.substring(last + 1);
  final head = raw.substring(0, last).replaceAll(RegExp(r'[.,]'), '');
  if (tail.length == 3) {
    // a thousands separator: 7.500 or 7,500
    return int.tryParse(raw.replaceAll(RegExp(r'[.,]'), ''))! * 100;
  }
  if (tail.length > 2) return null;
  return int.tryParse(head)! * 100 + int.parse(tail.padRight(2, '0'));
}
