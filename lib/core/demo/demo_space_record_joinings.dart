// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which records the Demo's joinings compare: the members, whoever left, and the customers of one space.
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import 'data/demo_feature_gate.dart';
import 'data/demo_record_joinings.dart';
import 'data/fake_billing_customers.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';

/// The joinings of the space [key], over the same members, customers and invoices its pages show. What would move is not
/// counted yet: no record of the Demo that can go has a pass or a coming class.
DemoRecordJoinings demoSpaceRecordJoinings(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeBillingCustomerRepository customers,
) {
  final space = fixture.space(key);
  final functions = DemoMoneyFunctions(space.workspaces);
  return DemoRecordJoinings(
    me: space.workspaces.myMember.id,
    // both rights are needed, so each is asked for by itself
    guard: (id) {
      functions
        ..require(WorkspaceFeature.billingCustomers, id, oneOf: const [WorkspacePermission.manageBillingCustomers])
        ..require(WorkspaceFeature.billingCustomers, id, oneOf: const [WorkspacePermission.manageMembers]);
    },
    recordOf: (workspaceId, id) {
      final member = [space.workspaces.myMember, ...space.workspaces.otherMembers].where((m) => m.id == id).firstOrNull;
      final party = customers.of(workspaceId).where((p) => p.subjectId == id).firstOrNull;
      if (member == null && party == null) return null;
      final d = party?.draft;
      return (
        number: member?.memberNumber ?? '',
        fields: {
          if (d != null) ...{
            'first_name': d.firstName, 'last_name': d.lastName, 'company': d.company, 'street': d.street,
            'postal_code': d.postalCode, 'city': d.city, 'country_code': d.countryCode, 'vat_id': d.vatId,
            'legal_id': d.legalId, 'email': d.email, 'phone': d.phone,
          },
        },
        moves: const {},
        invoices: space.money.invoices.where((i) => i.memberId == id).length,
        pastClasses: 0,
        hasLogin: member?.userId.isNotEmpty ?? false,
        isMember: member != null && member.status != MemberStatus.exited,
        worksHere: false,
      );
    },
  );
}
