// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a decision on what is the reader's own: for whom it waits, and what was decided alone. One wording for
// the bill, the claims, the payables and the refusal.
import '../../../core/privacy/recording_privacy.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/own_decision.dart';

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

/// The word of a button, saying that nobody else can do it when [rule] is that.
String ownActionLabel(AppLocalizations l10n, String action, OwnDecisionRule? rule) =>
    rule == OwnDecisionRule.sole ? l10n.decideAloneAction(action) : action;

/// Why a decision on one's own was refused, with who can take it when the server names somebody.
String ownDecisionRefusedText(AppLocalizations l10n, DecisionWaits waits) {
  final who = decisionPeople(l10n, waits);
  return who.isEmpty ? l10n.refusalDecideOwn : l10n.refusalDecideOwnWho(who);
}
