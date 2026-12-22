// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for whom a decision waits: one wording for the bills, the claims and the requests.
import '../../l10n/app_localizations.dart';
import '../codes/decision_waits.dart';
import '../privacy/recording_privacy.dart';

/// The people of [waits] as a sentence names them: the names, and how many more; empty when there is nobody. While
/// filming mode is on ([filming]) invented names stand in, as on every other page.
String decisionPeople(AppLocalizations l10n, DecisionWaits waits, {bool filming = false}) {
  final names = [
    for (final n in waits.who)
      if (filming) recordingName(n, n) else n,
  ].join(', ');
  if (waits.more <= 0) return names;
  return names.isEmpty ? l10n.decidePeopleUnnamed(waits.more) : l10n.decidePeopleAnd(names, waits.more);
}

/// "Waiting for: …", or that nobody can decide it.
String decisionWaitingText(AppLocalizations l10n, DecisionWaits waits, {bool filming = false}) {
  final who = decisionPeople(l10n, waits, filming: filming);
  return who.isEmpty ? l10n.decideNobody : l10n.decideWaitingFor(who);
}
