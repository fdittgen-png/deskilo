// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's business does beside the billing record when a customer becomes a member: the right and the function
// asked as the server asks them, and the row among the members.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'demo_feature_gate.dart';
import 'demo_orders_domain.dart' show BillingParty, BillingPartyDraft;
import 'demo_workspace_domain.dart';
import 'fake_managed_identity.dart';
import 'fake_member_terms.dart' show DemoStanding;
import 'fake_workspace_state.dart' show customerOnlyRow;

/// The members of one Demo business, as its customers reach them.
class DemoCustomerToMember {
  /// Over the members of [_members].
  const DemoCustomerToMember(this._members);

  final FakeManagedIdentity _members;

  /// Refuses who may not manage the members of [workspaceId].
  void requireRight(String workspaceId) {
    final space = _members.target(workspaceId);
    if (space != null && !effectivePermissions(_members.myMember, space).contains(WorkspacePermission.manageMembers)) {
      throw const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
    }
  }

  /// How [memberId] stands in the business; null for whoever is not among its members.
  DemoStanding? standingOf(String memberId) => _members.standingOf(memberId);

  /// What the business knows of [memberId] for a billing record: the details kept for somebody without an account, else
  /// the name they are shown under.
  BillingPartyDraft knownOf(String memberId) {
    final kept = _members.otherMembers.where((m) => m.id == memberId).firstOrNull?.managedIdentity;
    if (kept == null || kept.isEmpty) {
      final [...first, last] = (_members.memberNames[memberId] ?? '').split(' ');
      return BillingPartyDraft(firstName: first.join(' '), lastName: last);
    }
    return BillingPartyDraft(
      courtesy: kept.courtesy.wire,
      firstName: kept.firstName,
      lastName: kept.lastName,
      company: kept.company,
      street: kept.street,
      postalCode: kept.postalCode,
      city: kept.city,
      subdivision: kept.subdivision,
      countryCode: kept.countryCode,
      vatId: kept.vatId,
      legalId: kept.legalId,
      email: kept.email,
      phone: kept.phone,
    );
  }

  /// Refuses who may not manage the members of [workspaceId], then while members without an account are switched off.
  void require(String workspaceId) {
    requireRight(workspaceId);
    demoRequireFeature(_members, WorkspaceFeature.managedProfiles, workspaceId: workspaceId);
  }

  /// Has the members answered with the rows of those among [customers] who are only a customer, archived ones too.
  void listCustomers(List<BillingParty> Function(String workspaceId) customers) =>
      _members.customerRows = (workspaceId) => [
    for (final party in customers(workspaceId))
      if (party.isCustomerOnly)
        customerOnlyRow(
          party.subjectId,
          workspaceId,
          capacity: party.capacity,
          paymentMethod: party.paymentMethod?.wireName,
          oneTime: party.oneTime,
        ),
  ];

  /// Puts [customer] among the members of [workspaceId] under the details of the billing record.
  void takeIn(String workspaceId, BillingParty customer) =>
      _members.takeCustomerIn(customer.subjectId, workspaceId, customer.draft.toWire());
}
