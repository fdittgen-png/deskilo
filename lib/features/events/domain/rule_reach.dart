// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an approval rule can ever be satisfied. The people who can
// decide under a rule are counted the way the server counts them when it
// calls a rule short (`workspace_readiness`, 0399), among the active
// members: every owner; under the 'members' scope every one of them;
// under 'listed' the listed persons; under 'admins' the administrators
// when the rule admits them, all of them or only the listed ones. Any
// other scope admits the owners alone. A rule asking for more approvals
// than that holds its requests forever. Nobody decides their own request, so
// a rule is asked for each person who might ask, without that person.
import 'dart:math';

import 'validation_policy.dart';

/// One active member, as far as deciding goes; [asks] says whether they might file a request: somebody with a login who
/// is no kiosk.
typedef Decider = ({String id, bool isOwner, bool isAdmin, bool asks});

/// How many of the active members [people] can decide a request under
/// [policy].
int decidersUnder(ValidationPolicy policy, Iterable<Decider> people) =>
    people.where((m) => _admits(policy, m)).length;

/// Whether [policy] names [m].
bool _admits(ValidationPolicy policy, Decider m) =>
    m.isOwner ||
    switch (policy.validatorScope) {
      'members' => true,
      'listed' => policy.eligibleAdminIds.contains(m.id),
      'admins' =>
        m.isAdmin &&
            policy.adminsMayValidate &&
            (policy.eligibleAdminIds.isEmpty ||
                policy.eligibleAdminIds.contains(m.id)),
      _ => false,
    };

/// The ids of those of the active members [people] whose yes completes a
/// request under [policy] now. A rule for one person that asks for the
/// owner's yes is the owners' alone: no other yes completes it.
List<String> whoDecides(ValidationPolicy policy, Iterable<Decider> people) => [
  for (final m in people)
    if (_admits(policy, m) &&
        (m.isOwner || !policy.ownerRequired || policy.requiredCount > 1))
      m.id,
];

/// Whether [me] is an owner nobody else decides beside under [policy], and
/// so decides their own requests: only a rule for one person allows it.
bool decidesOwnAlone(
  ValidationPolicy policy,
  Iterable<Decider> people,
  String? me,
) =>
    policy.requiredCount <= 1 &&
    people.any((m) => m.id == me && m.isOwner) &&
    whoDecides(policy, people).every((id) => id == me);

/// How many of [people] can decide a request under [policy] when the person for whom the fewest are left asks for it. An
/// owner whom one yes satisfies decides alone where nobody else can, and is no such person; an owner who may validate
/// their own counts for one, except where one decides after the other.
int fewestDeciders(ValidationPolicy policy, Iterable<Decider> people) {
  final all = decidersUnder(policy, people);
  final ownCounts = policy.ownerMaySelfValidate && !policy.sequential;
  return [
    all,
    for (final a in people)
      if (a.asks && _admits(policy, a) && !(a.isOwner && policy.requiredCount <= 1))
        all - (a.isOwner && ownCounts ? 0 : 1),
  ].reduce(min);
}

/// Whether [policy] leaves the request of somebody without enough people to decide it.
bool ruleIsShort(ValidationPolicy policy, Iterable<Decider> people) =>
    policy.requiredCount > fewestDeciders(policy, people);
