// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces whoever keeps the money opens. The administrator walks, who holds the finance rights without being the owner.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.admin, space: 'pezenas', signedIn: true);

/// Every supplier with what its form holds.
Future<List<String>> _suppliers(RoleApp app) async => [
  for (final s in await app.app.read(supplierRepositoryProvider).fetchSuppliers(app.workspace.id))
    '${s.id} ${s.number} ${s.name} ${s.street} ${s.city} ${s.bankRevision}',
];

/// Every amount of the lease with the day it starts.
Future<List<String>> _lease(RoleApp app) async => [
  for (final l in await app.app.read(premisesLeaseRepositoryProvider).fetchLeases(app.workspace.id))
    for (final t in l.terms) '${t.id} ${t.amountCents} ${t.effectiveFrom}',
];

/// What the role walks.
///
/// On the desk a supplier is edited from the menu of its row, not from the record beside the table: that record overflows,
/// and the coverage record names it as blocked.
final financeWalks = [
  SurfaceWalk(
    'a new supplier',
    row: 'lib/features/money/presentation/widgets/supplier_dialogs.dart::showSupplierDialog::showTask>_SupplierDialog',
    page: '/money/suppliers',
    taps: const ['supplier-add'],
    facts: (app) async => ['Add supplier'],
    last: 'supplier-save',
    leave: 'supplier-cancel',
    type: const {'supplier-name': 'Not kept'},
    store: _suppliers,
  ),
  SurfaceWalk(
    'a supplier bought from today',
    row: 'lib/features/money/presentation/widgets/supplier_dialogs.dart::showSupplierDialog::showTask>_SupplierDialog',
    page: '/money/suppliers',
    taps: const ['?records-row-demo-supplier-landlord>records-action-more', 'supplier-edit-demo-supplier-landlord|text:Edit supplier'],
    facts: (app) async {
      final all = await app.app.read(supplierRepositoryProvider).fetchSuppliers(app.workspace.id);
      final s = all.firstWhere((s) => s.id == 'demo-supplier-landlord');
      return [s.name, s.number, s.city];
    },
    last: 'supplier-save',
    leave: 'supplier-cancel',
    store: _suppliers,
  ),
  SurfaceWalk(
    'the bank details of a supplier',
    row: 'lib/features/money/presentation/widgets/supplier_bank_dialog.dart::showSupplierBankDialog::showScopedFormSheet>_BankHistory',
    page: '/money/suppliers',
    taps: const ['?records-row-demo-supplier-landlord>records-action-more', 'supplier-bank-demo-supplier-landlord|text:Bank details'],
    facts: (app) async {
      final all = await app.app.read(supplierRepositoryProvider).fetchSuppliers(app.workspace.id);
      return [all.firstWhere((s) => s.id == 'demo-supplier-landlord').name];
    },
    last: 'supplier-bank-save',
    leave: 'form-sheet-cancel',
    type: const {'supplier-bank-holder': 'Not kept'},
    store: _suppliers,
  ),
  SurfaceWalk(
    'the lease of the premises',
    row: 'lib/features/money/presentation/widgets/premises_lease_sheet.dart::showPremisesLeaseSheet::showAppSheet>PremisesLeaseView',
    page: '/money/purchases',
    taps: const ['premises-lease-button'],
    facts: (app) async {
      final lease = (await app.app.read(premisesLeaseRepositoryProvider).fetchLeases(app.workspace.id)).first;
      return [for (final t in lease.terms) '€${grouped(t.amountCents)}'];
    },
    last: 'lease-commitments-demo-lease-premises',
    leave: 'sheet-close',
    store: _lease,
  ),
  SurfaceWalk(
    'an engagement without a quote',
    row: 'lib/features/money/presentation/engagements/direct_engagement_sheet.dart::showDirectEngagementSheet::showAppFormSheet>DirectEngagementInput',
    page: '/money/engagements',
    taps: const ['engagement-new'],
    facts: (app) async => ['Nordlicht GmbH'],
    last: 'engagement-direct-save',
    leave: 'form-sheet-cancel',
    type: const {'engagement-direct-description': 'Not kept'},
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkFinance() => walkRole(
  'finance',
  _walker,
  financeWalks,
  writes: const [
    SurfaceWrite(
      'a supplier added is the same from the purchases',
      page: '/money/suppliers',
      open: ['supplier-add'],
      type: {'supplier-name': 'Papeterie du Port', 'supplier-city': 'Sète'},
      save: 'supplier-save',
      store: _suppliers,
      listed: ['Papeterie du Port'],
      secondPage: '/money/purchases',
      reopen: ['suppliers-button', '?records-row-{id}>records-action-more', 'supplier-edit-{id}|text:Edit supplier'],
      detail: ['Papeterie du Port', 'Sète'],
    ),
  ],
);
