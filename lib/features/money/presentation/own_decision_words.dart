// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a decision on what is the reader's own: for whom it waits, and what was decided alone. One wording for
// the bill, the claims, the payables and the refusal.
import '../../../core/l10n/decision_waits_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/own_decision.dart';

export '../../../core/l10n/decision_waits_labels.dart';

/// The word of a button, saying why the reader may take their own decision when [rule] is that nobody else can, or that
/// they try it on the test side.
String ownActionLabel(AppLocalizations l10n, String action, OwnDecisionRule? rule) => switch (rule) {
  OwnDecisionRule.sole => l10n.decideAloneAction(action),
  OwnDecisionRule.testSide => l10n.testSideAction(action),
  OwnDecisionRule.limit || null => action,
};

/// The line under a decision offered only because this is the test side: who, of [live], would take it on the live
/// side. Null where [rule] is another one or nobody is known.
String? liveDecisionText(AppLocalizations l10n, OwnDecisionRule? rule, DecisionWaits live, {bool filming = false}) {
  if (rule != OwnDecisionRule.testSide) return null;
  final who = decisionPeople(l10n, live, filming: filming);
  return who.isEmpty ? null : l10n.testSideLiveDecides(who);
}

/// Why a decision on one's own was refused, with who can take it when the server names somebody. While the app is filmed
/// ([filming]) the people are named as on the page the refusal stands on.
String ownDecisionRefusedText(AppLocalizations l10n, DecisionWaits waits, {required bool filming}) {
  final who = decisionPeople(l10n, waits, filming: filming);
  return who.isEmpty ? l10n.refusalDecideOwn : l10n.refusalDecideOwnWho(who);
}
