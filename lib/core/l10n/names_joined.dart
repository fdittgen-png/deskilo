// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Names said as one list, as the reader's language joins them.
import '../../l10n/app_localizations.dart';

/// A name that begins with the sound of i ("Inès", "Hilario", "Yves"), before which Spanish says "e" and not "y"; one
/// that begins with a diphthong ("Hiedra", "Yago") keeps "y".
final _beginsWithI = RegExp(r'^(h?[iíì]|y)(?![aeouáéó])', caseSensitive: false);

/// [names] as one list: "A", "A and B", "A, B and C"; empty for nobody.
String namesJoined(AppLocalizations l10n, Iterable<String> names) {
  final all = names.toList();
  if (all.length < 2) return all.firstOrNull ?? '';
  final last = all.removeLast();
  final before = all.reduce(l10n.sessionLeadersNext);
  return _beginsWithI.hasMatch(last)
      ? l10n.sessionLeadersLastBeforeI(before, last)
      : l10n.sessionLeadersLast(before, last);
}
