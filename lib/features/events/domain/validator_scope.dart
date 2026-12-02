// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- who validates a rule (#732), as a named value: the policy's
// `validator_scope` wire.

/// Who may validate under a rule, besides the owner.
enum ValidatorScope {
  /// The administrators (all, or the chosen ones).
  admins('admins'),

  /// Exactly the listed persons.
  listed('listed'),

  /// Every active member.
  members('members'),

  /// A scope a newer server knows; kept as it was when the rule is saved.
  unknown('');

  const ValidatorScope(this.wire);

  final String wire;

  static ValidatorScope fromWire(String? raw) {
    for (final s in values) {
      if (s != unknown && s.wire == raw) return s;
    }
    return unknown;
  }
}
