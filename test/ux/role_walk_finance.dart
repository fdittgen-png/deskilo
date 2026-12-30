// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces whoever keeps the money opens. The administrator walks, who holds the finance rights without being the owner.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/to_pay.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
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

/// The bills the landlord of the Demo is still owed for, in the order its record lists them.
Future<List<String>> _owed(RoleApp app) async {
  final page = await app.app
      .read(purchaseRepositoryProvider)
      .fetchToPay(app.workspace.id, (list: ToPayList.open, kind: CreditorKind.supplier, supplierId: 'demo-supplier-landlord'));
  return [for (final r in page.rows) r.obligation.id];
}

/// What the role walks.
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
    'a supplier beside the table',
    row: 'lib/features/money/presentation/screens/suppliers_desk.dart::SuppliersDesk._table::RecordsTable>-',
    page: '/money/suppliers',
    taps: const ['records-row-demo-supplier-landlord'],
    beside: 'supplier-panel-demo-supplier-landlord',
    facts: (app) async => ['SCI Les Remparts', for (final id in await _owed(app)) 'key:payable-$id'],
    // the bills are listed by id, so the last of the past rents is the highest of these the Demo has reached
    last: [for (var k = 9; k >= 5; k--) 'payable-demo-payable-demo-bill-rent-$k'].join('|'),
    leave: 'supplier-close',
    sizes: deskSizes,
    sizesReason: 'below the desk a supplier opens on a page of its own',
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
void walkFinance() => walkRole('finance', _walker, financeWalks);

/// Declares the write of the role. It has a test file of its own: every app a file starts stays in memory until the file
/// ends, and the walks above already start one each.
void writeFinance() => walkRole(
  'finance',
  _walker,
  const [],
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
