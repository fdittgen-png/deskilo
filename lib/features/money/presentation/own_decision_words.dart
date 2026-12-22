// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a decision on what is the reader's own: for whom it waits, and what was decided alone. One wording for
// the bill, the claims, the payables and the refusal.
import '../../../core/l10n/decision_waits_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/own_decision.dart';

export '../../../core/l10n/decision_waits_labels.dart';

/// The word of a button, saying that nobody else can do it when [rule] is that.
String ownActionLabel(AppLocalizations l10n, String action, OwnDecisionRule? rule) =>
    rule == OwnDecisionRule.sole ? l10n.decideAloneAction(action) : action;

/// Why a decision on one's own was refused, with who can take it when the server names somebody.
String ownDecisionRefusedText(AppLocalizations l10n, DecisionWaits waits) {
  final who = decisionPeople(l10n, waits);
  return who.isEmpty ? l10n.refusalDecideOwn : l10n.refusalDecideOwnWho(who);
}
