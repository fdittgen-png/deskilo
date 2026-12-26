// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #982 — the nine permissions: in the catalog, with defaults that keep
// what admins could always do and withhold what only owners could.
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen_labels.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 24→25 (2026-10-02): #1921 viewAnalytics — read aggregated operational
  // KPIs without holding a write right.
  // 25→31 (2026-10-04): the everyday features are permissions — useMessages,
  // makeReservations, viewCalendar, viewDirectory, viewMyMoney, viewDocuments.
  // 31→32 (2026-10-16): #2573 managePurchases — capture the supplier bills.
  // 32→33 (2026-10-17): #2574 recordOutgoingPayments — record cash paid out.
  // 33→34 (2026-10-18): #2569 manageLease — record the premises lease.
  // 34→35 (2026-11-03): #3278 managePrivacy — personal data and rights requests.
  // 35→38 (2026-11-13): #3824 viewStock, manageStock, approveStockAdjustments.
  // 38→39 (2026-11-20): #4164 manageBillingCustomers — the billing customers.
  // 39→40 (2026-11-22): #4295 countStock — the blind count of a cycle count task.
  // 40→41 (2026-11-25): #4448 configureTill — lay out the tills.
  // 41→42 (2026-11-25): #4476 overrideTillPrice — a till price other than the item's, with a reason.
  // 42→43 (2026-12-01): #4575 approveCounterDiscounts — a discount above the limit approved at the till.
  // 43→45 (2026-12-06): #3635 viewRoster and checkInSessions — a session's roster and its check-in.
  // 45→49 (2026-12-14): #4182 the client records — read, write, consent and administer, none an admin default.
  // 49→50 (2026-12-18): #4356 bookOwnAppointments — a practitioner books an appointment for their own client.
  // 50→51 (2026-12-21): reserveRooms — a practitioner reserves a room for themselves.
  // 51→52 (2026-12-24): auditClientRecords — the list of who read a client's record, nobody's by default but the owner's.
  // 52→54 (2026-12-24): viewPay and managePay — the terms and the bank accounts of the employed, the owner's side's by default.
  // 54→55 (2026-12-26): recordProjectTime — a member records their own time on a project; an everyday right.
  test('the catalog carries 55 permissions, wire names equal to Dart names',
      () {
    expect(WorkspacePermission.values, hasLength(55));
    for (final p in WorkspacePermission.values) {
      expect(p.wireName, p.name);
    }
  });

  test('every permission has a human label, never its wire name', () {
    final l10n = AppLocalizationsEn();
    for (final p in WorkspacePermission.values) {
      expect(permissionLabel(l10n, p), isNot(p.name), reason: '$p');
    }
  });

  test('admin defaults: the five that admins always had, not the four '
      'that were owner-only', () {
    final admin = defaultPermissionsFor(PermissionRole.admin);
    expect(admin, containsAll([
      WorkspacePermission.manageSites,
      WorkspacePermission.manageReservations,
      WorkspacePermission.operateKiosk,
      WorkspacePermission.exportData,
      WorkspacePermission.viewPersonalData,
    ]));
    for (final p in [
      WorkspacePermission.manageBilling,
      WorkspacePermission.designDocuments,
      WorkspacePermission.manageIntegrations,
      WorkspacePermission.manageConfiguration,
      // #989 — pushing to production stays with the owner; refreshing
      // the dev and entering the prod are an admin's.
      WorkspacePermission.deployToProd,
      // #2573 — supplier bills are captured by who is given the right.
      WorkspacePermission.managePurchases,
      // #2574 — cash paid out is recorded by who is given the right.
      WorkspacePermission.recordOutgoingPayments,
      // #2569 — the lease is recorded by who is given the right.
      WorkspacePermission.manageLease,
      WorkspacePermission.managePrivacy,
      // #3824 — goods are moved by who is given the right.
      WorkspacePermission.viewStock,
      WorkspacePermission.manageStock,
      WorkspacePermission.approveStockAdjustments,
      // #4164 — billing customers are managed by who is given the right.
      WorkspacePermission.manageBillingCustomers,
      // #4295 — the blind count is given by the owner, a role or the matrix.
      WorkspacePermission.countStock,
    ]) {
      expect(admin, isNot(contains(p)), reason: '$p stays with the owner');
    }
    expect(defaultPermissionsFor(PermissionRole.coOwner),
        WorkspacePermission.values.toSet());
    expect(defaultPermissionsFor(PermissionRole.member), isEmpty);
  });
}
