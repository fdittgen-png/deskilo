// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an approval rule can ever be satisfied. The people who can
// decide under a rule are counted the way the server counts them when it
// calls a rule short (`workspace_readiness`, 0399), among the active
// members: every owner; under the 'members' scope every one of them;
// under 'listed' the listed persons; under 'admins' the administrators
// when the rule admits them, all of them or only the listed ones. Any
// other scope admits the owners alone. A rule asking for more approvals
// than that holds its requests forever.
import 'validation_policy.dart';

/// One active member, as far as deciding goes.
typedef Decider = ({String id, bool isOwner, bool isAdmin});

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

/// Whether [policy] asks for more approvals than [people] can give.
bool ruleIsShort(ValidationPolicy policy, Iterable<Decider> people) =>
    policy.requiredCount > decidersUnder(policy, people);
