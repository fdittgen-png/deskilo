// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 / #2603 -- who sees which gated section of a member's page, as a
// table on the decision (no taps): the page only maps each section to its
// widget.
import 'package:deskilo/features/members/domain/member_page_sections.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page with every switch on.
MemberPageFacts _with({
  bool isSelf = false,
  bool memberActive = true,
  bool kiosk = false,
  bool admin = false,
  bool giveRoles = false,
  bool featuresOn = true,
}) => MemberPageFacts(
  isSelf: isSelf,
  memberActive: memberActive,
  memberIsKiosk: kiosk,
  canAdmin: admin,
  canGiveRoles: giveRoles,
  rolesOn: featuresOn,
  paymentTermsOn: featuresOn,
);

void main() {
  const roles = MemberPageSection.roles;
  const terms = MemberPageSection.paymentTerms;

  final table = <String, (MemberPageFacts, Set<MemberPageSection>)>{
    'a plain member looking at another': (_with(), {}),
    'an administrator': (_with(admin: true), {roles, terms}),
    'a role giver': (_with(giveRoles: true), {roles}),
    'my own page': (_with(isSelf: true), {roles, terms}),
    'a kiosk member, seen by an administrator': (_with(kiosk: true, admin: true), {terms}),
    'a paused member': (_with(memberActive: false), {}),
    'every feature off': (_with(featuresOn: false, admin: true), {}),
  };

  for (final MapEntry(key: name, value: (facts, expected)) in table.entries) {
    test(name, () => expect(memberPageSections(facts), expected));
  }
}
