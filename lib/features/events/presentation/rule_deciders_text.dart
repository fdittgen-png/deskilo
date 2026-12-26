// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who can decide now under an approval rule, as one line of its card.
import '../../../core/l10n/decision_waits_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/rule_reach.dart';
import '../domain/validation_policy.dart';

/// The most names a card lists before it counts the others.
const _namesShown = 5;

/// That [policy], which is short, asks for more approvals than [people] can give: at all, or once one of those who decide
/// asks themselves.
String ruleShortText(AppLocalizations l10n, ValidationPolicy policy, Iterable<Decider> people) {
  final able = decidersUnder(policy, people);
  return policy.requiredCount > able
      ? l10n.setupApprovalsRuleShort(policy.requiredCount, able)
      : l10n.ruleShortForDecider(policy.requiredCount, fewestDeciders(policy, people));
}

/// Who decides under [policy] among [people], the active members with a login: their [names], that it is only the reader
/// [me], who then decides their own, or how many the rule asks for beyond the people left when one of them asks.
String ruleDecidersText(
  AppLocalizations l10n,
  ValidationPolicy policy,
  List<Decider> people, {
  required Map<String, String> names,
  required String? me,
  bool filming = false,
}) {
  if (ruleIsShort(policy, people)) {
    return ruleShortText(l10n, policy, people);
  }
  if (decidesOwnAlone(policy, people, me)) return l10n.ruleOnlyYou;
  final ids = whoDecides(policy, people);
  final known = [for (final id in ids) ?names[id]].where((n) => n.trim().isNotEmpty).take(_namesShown).toList();
  final who = decisionPeople(l10n, (who: known, more: ids.length - known.length), filming: filming);
  return who.isEmpty ? l10n.decideNobody : l10n.ruleCanDecideNow(who);
}
