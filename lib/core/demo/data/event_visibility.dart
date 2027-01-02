// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3293 — which permission lets a member read another member's event of a
// type: event_type_view_permissions (0650, with 0666's privacy branch), the
// map events_select reads through event_types_in_view (0613). The Demo's
// event repository asks it with the persona's effective permissions, so an
// administrator whose matrix lacks viewFinances and issueInvoices reads
// nobody else's payment there either.

import '../seed/demo_flags.dart';
import 'demo_role_changes.dart';
import 'demo_workspace_domain.dart';
import 'event_repository.dart';
import 'workspace_repository.dart';
import 'workspace_roles_repository.dart';

/// The acting member's effective permissions in the space [workspaceId]:
/// the matrix of their role and, while customRoles is on, what the space's
/// own roles grant them (has_permission_raw, 0247).
Set<WorkspacePermission> Function() _viewerPermissions(
  FakeWorkspaceRepository space,
  FakeWorkspaceRoles roles,
  String workspaceId,
  String Function() actor,
) =>
    () => effectivePermissions(
      space.memberOf(actor()),
      space.workspaces.where((w) => w.id == workspaceId).firstOrNull,
      custom: roles.grantedTo(actor()),
    );

/// Wires [events] of the space [workspaceId] to its people: what [actor], the signed-in member, may read, and who can
/// decide a waiting request.
void wireEventPeople(
  FakeEventRepository events,
  FakeWorkspaceRepository space,
  FakeWorkspaceRoles roles,
  String workspaceId,
  String Function() actor,
) {
  workspace() => space.workspaces.where((w) => w.id == workspaceId).firstOrNull;
  final changes = DemoRoleChanges(events: events, space: space, roles: roles, workspaceId: workspaceId, actor: actor);
  space.roleChanges = changes;
  roles.changes = changes;
  final held = _viewerPermissions(space, roles, workspaceId, actor);
  space.heldRights = held;
  events
    ..viewerPermissions = held
    ..people = (() => [
      for (final m in [space.myMember, ...space.otherMembers])
        (
          member: m,
          name: space.memberNames[m.id] ?? '',
          rights: effectivePermissions(m, workspace(), custom: roles.grantedTo(m.id)),
        ),
    ])
    ..testSide = (() => space.testSideIds.contains(workspaceId))
    ..practises = (() => space.practisesAlone(workspaceId))
    ..purchasesOn = (() => demoKeepsPurchases(workspace()?.featureFlags ?? const {}))
    ..inputVatOn = (() => demoDeductsVat(workspace()?.featureFlags ?? const {}));
}

/// Who reads an event of each type beyond the person who asked and the person it is about, as the server's
/// event_type_entries rows say (1178; event_type_registry_test keeps the two equal). A type with no entry is read by
/// whoever manages the configuration.
const Map<String, List<String>> _viewers = {
  'adjustment': ['viewFinances', 'issueInvoices'],
  'badge_security_alert': ['workspaceSettings'],
  'billing_party_link_requested': ['manageMembers'],
  'business_rest': ['workspaceSettings'],
  'whatsapp_link_broken': ['workspaceSettings', 'manageIntegrations'],
  'commitment_variance': ['managePurchases', 'viewFinances'],
  'credential_change': ['manageIntegrations'],
  'einvoice_outcome_unknown': ['issueInvoices'],
  'expense': ['approveExpenses', 'viewFinances'],
  'expense_repartition': ['approveExpenses', 'viewFinances'],
  'expense_schedule': ['approveExpenses', 'viewFinances'],
  'invoice_issue': ['viewFinances', 'issueInvoices'],
  'invoice_issued': ['viewFinances', 'issueInvoices'],
  'invoice_payment': ['viewFinances', 'issueInvoices'],
  'invoice_payment_reversed': ['viewFinances', 'issueInvoices'],
  'invoice_reminder': ['viewFinances', 'issueInvoices'],
  'invoice_void': ['viewFinances', 'issueInvoices'],
  'invoice_writeoff': ['viewFinances', 'issueInvoices'],
  'kiosk_device': ['workspaceSettings'],
  'lease_change': ['manageLease', 'viewFinances'],
  'matrix_change': ['manageRoles', 'manageMembers'],
  'member_join': ['manageMembers'],
  'member_left': ['manageMembers'],
  'member_roles_left': ['manageMembers'],
  'member_status_change': ['manageMembers'],
  'party_link_requested': ['manageMembers'],
  'payment': ['viewFinances', 'issueInvoices'],
  'payment_attempt_unreadable': ['viewFinances'],
  'payment_instructions_change': ['manageIntegrations'],
  'payment_terms_change': ['paymentTermsEdit', 'viewNegotiations'],
  'price_negotiation': ['viewNegotiations'],
  'privacy_incident': ['managePrivacy'],
  'purchase_hold_ended': ['viewFinances', 'approveExpenses'],
  'purchase_tax_qualified': ['viewFinances', 'approveExpenses'],
  'quota': ['manageReservations', 'viewFinances', 'issueInvoices'],
  'refund': ['viewFinances', 'issueInvoices'],
  'reservation': ['manageReservations'],
  'reservation_delete': ['manageReservations'],
  'role_change': ['manageMembers'],
  'service_charge': ['viewFinances', 'issueInvoices'],
  'session_booked': [],
  'session_called_off': [],
  'session_late_check_in': ['checkInSessions'],
  'session_substitute': ['manageServices'],
  'member_absence': ['manageMembers'],
  'project_time': ['issueInvoices'],
  'session_room_reservation': ['manageServices'],
  'session_moved': [],
  'session_booked_late': [],
  'session_cancelled_late': [],
  'session_below_minimum': [],
  'session_pass_ending': [],
  'session_request_accepted': [],
  'session_request_declined': [],
  'session_room_moved': [],
  'session_room_reserved': [],
  'session_teacher_account': [],
  'session_join_request': ['manageReservations', 'manageServices'],
  'session_place_offered': [],
  'session_reminder': [],
  'settlement_review': ['viewFinances'],
  'space_reservation': ['manageReservations'],
  'stock_count_overdue': ['manageStock'],
  'stock_low': ['manageStock', 'managePurchases'],
  'subscription_change': ['manageMembers'],
  'supplier_party_link': ['managePurchases'],
  'sole_decision': ['viewFinances', 'approveExpenses'],
  'usage_correction': ['viewFinances', 'issueInvoices'],
  'usage_record_delete': ['viewFinances', 'issueInvoices'],
};

/// The permissions any one of which reads an event of [type] (a db name).
Set<WorkspacePermission> eventTypeViewPermissions(String type) {
  final names = _viewers[type] ?? const ['manageConfiguration'];
  return {
    for (final p in WorkspacePermission.values)
      if (names.contains(p.name)) p,
  };
}
