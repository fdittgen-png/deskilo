// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's business does beside the billing record when a customer becomes a member: the right and the function
// asked as the server asks them, and the row among the members.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'demo_feature_gate.dart';
import 'demo_orders_domain.dart' show BillingParty;
import 'demo_workspace_domain.dart';
import 'fake_managed_identity.dart';

/// The members of one Demo business, as its customers reach them.
class DemoCustomerToMember {
  /// Over the members of [_members].
  const DemoCustomerToMember(this._members);

  final FakeManagedIdentity _members;

  /// Refuses who may not manage the members of [workspaceId], then while members without an account are switched off.
  void require(String workspaceId) {
    final space = _members.target(workspaceId);
    if (space != null && !effectivePermissions(_members.myMember, space).contains(WorkspacePermission.manageMembers)) {
      throw const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
    }
    demoRequireFeature(_members, WorkspaceFeature.managedProfiles, workspaceId: workspaceId);
  }

  /// Puts [customer] among the members of [workspaceId] under the details of the billing record.
  void takeIn(String workspaceId, BillingParty customer) =>
      _members.takeCustomerIn(customer.subjectId, workspaceId, customer.draft.toWire());
}
