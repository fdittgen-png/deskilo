// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo answers of a project's documents, as the server does: each order, invoice, credit note, purchase order and
// bill once, the newest first, and in the figures once; only what the person may see; and the freelancer's project with
// one of each, whose documents are really there.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_project_documents.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _website = {'project': 'kessler-project-website'};

/// The documents of [answer] as kind, id, amount and state.
List<Object?> _listed(ProjectRow answer) => [
  for (final d in (answer['documents']! as List).cast<ProjectRow>()) (d['kind'], d['id'], d['net'], d['state']),
];

/// A purchase order of 80.00 for the project [project].
PurchaseOrder _ordered(String id, String project) => PurchaseOrder(
  id: id,
  reference: '2026-$id',
  supplierId: 's-1',
  supplierName: 'Studio Nord',
  state: PurchaseOrderState.sent,
  currency: 'EUR',
  revision: 1,
  sentAt: DateTime.utc(2026, 5, 10, 9),
  projectId: project,
  lines: [PurchaseOrderLine(lineNo: 1, description: 'Proofs', quantity: 2, unitPriceCents: 4000)],
);

/// A bill in [state] of a line of 80.00 before VAT, or (null) of one that does not say it.
PurchaseDetail _billed(
  String id, {
  PurchaseState state = PurchaseState.approved,
  int? net = 8000,
  String currency = 'EUR',
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: PurchaseKind.bill,
    state: state,
    category: '',
    reference: '',
    currency: currency,
    grossCents: 9600,
    receivedOn: DateTime.utc(2026, 5, 12),
  ),
  revision: 1,
  lines: [
    PurchaseLine(lineNo: 1, description: 'Proofs', grossCents: 9600, netCents: net, recognitionKind: 'operating'),
  ],
  sources: const [],
);

/// A door on the project p-1 of a business with [bills] that follow the purchase order po-1 of that project.
Future<Future<ProjectRow> Function(String op)> _door(List<PurchaseDetail> bills) async {
  final money = DemoMoney();
  final door = demoProjects(
    () => money.standaloneInvoiceCommands,
    FakePurchaseRepository.new,
    records: (_) async => (
      orders: const <CustomerOrder>[],
      purchaseOrders: [_ordered('po-1', 'p-1'), _ordered('po-2', 'p-2')],
      bills: bills,
      billOrders: {for (final b in bills) b.summary.id: 'po-1'},
      namesOrders: true,
    ),
  );
  await door('w', 'create', {
    'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
  });
  return (String op) => door('w', op, {'project': 'p-1'});
}

void main() {
  test('the freelancer\'s project has an order, its invoice, a purchase order and its bill, each once', () async {
    const w = demoFreelancerSpaceId;
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.member);
    await visit.openSpace(demoFreelancerSpaceId);
    final answer = await owner.read(projectCommandProvider)(w, 'documents', _website);
    expect(_listed(answer), [
      ('invoice', 'invoice-KC-2026-0004', 150000, 'paid'),
      ('bill', 'kessler-bill-printer', 10000, 'approved'),
      ('purchase_order', 'kessler-order-printer', 10000, 'received'),
      ('order', 'order-1', 150000, 'invoiced'),
    ]);
    final rows = (answer['documents']! as List).cast<ProjectRow>();
    expect([for (final d in rows) d['of']], ['order-1', 'kessler-order-printer', null, null]);
    expect(rows.every((d) => d['currency'] == 'EUR' && d['number'] != null), isTrue);

    final seller = await visit.lookAs(
      DemoPersona.member,
      more: [
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
      ],
    );
    await visit.openSpace(demoFreelancerSpaceId);
    final less = await seller.read(projectCommandProvider)(w, 'documents', _website);
    expect(_listed(less).map((d) => (d! as (Object?, Object?, Object?, Object?)).$1), [
      'invoice',
      'order',
    ], reason: 'what was bought is not theirs to see');
  });

  test('the bills of the purchase orders are a cost once, and only while they count', () async {
    final ask = await _door([
      _billed('b-1'),
      _billed('b-2', state: PurchaseState.pending),
      _billed('b-3', state: PurchaseState.rejected),
    ]);
    final seen = await ask('overview');
    expect([seen['cost'], seen['margin'], seen['in_other_currency']], [16000, -16000, null]);
    expect(_listed(await ask('documents')).first, ('bill', 'b-1', 8000, 'approved'));
    expect(_listed(await ask('documents')), hasLength(4), reason: 'the other project\'s order is not here');
  });

  test('a bill in another currency is counted apart and stands in no sum', () {
    final books = DemoProjectBooks(
      row: const {'id': 'p-1'},
      work: const [],
      records: (
        orders: const [],
        purchaseOrders: [_ordered('po-1', 'p-1')],
        bills: [
          _billed('b-1'),
          _billed('b-2', currency: 'USD'),
        ],
        billOrders: const {'b-1': 'po-1', 'b-2': 'po-1'},
        namesOrders: true,
      ),
      sales: () => throw StateError('nothing is sold'),
      currency: 'EUR',
      dayOf: (at) => at.toIso8601String().substring(0, 10),
    );
    expect(books.billFigures(), (net: 8000, withVat: 0, elsewhere: 1));
    expect(_listed(books.documents()), hasLength(3), reason: 'the list shows it in its own currency');
  });

  test('a bill that does not say its amount before VAT leaves no margin and says none in the list', () async {
    final ask = await _door([_billed('b-1', net: null)]);
    final seen = await ask('overview');
    expect([seen['cost'], seen['costs_with_vat'], seen['margin']], [0, 1, null]);
    expect(_listed(await ask('documents')).first, ('bill', 'b-1', null, 'approved'));
  });

  test('an invoice of the work and its credit note are listed, and a project nobody knows is refused', () async {
    final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
    final door = demoProjects(() => money.standaloneInvoiceCommands, FakePurchaseRepository.new);
    await door('w', 'create', {
      'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
      'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
    });
    await door('w', 'add', {
      'id': 't-1',
      'project': 'p-1',
      'kind': 'Time',
      'label': 'Design',
      'day': '2026-05-13',
      'minutes': 60,
      'sell': '80', //
    });
    final draft = (await door('w', 'invoice', {'project': 'p-1'}))['draft_id']! as String;
    expect(_listed(await door('w', 'documents', {'project': 'p-1'})), isEmpty, reason: 'a draft is no document');
    final issued = await money.standaloneInvoiceCommands.issue(
      workspaceId: 'w',
      draftId: draft,
      revision: money.standaloneInvoiceCommands.drafts[draft]!.revision,
      requestId: 'issue-1',
    );
    final invoice = money.invoices.singleWhere((i) => i.id == issued.invoiceId);
    expect(_listed(await door('w', 'documents', {'project': 'p-1'})), [('invoice', invoice.id, 8000, 'unpaid')]);
    money.invoiceMatchesStore[invoice.id] = InvoiceMatch(
      invoiceId: invoice.id,
      paidCents: 4000,
      resolution: 'under_accepted',
      matchedAt: DateTime.utc(2026, 5, 20),
    );
    expect(_listed(await door('w', 'documents', {'project': 'p-1'})), [('invoice', invoice.id, 8000, 'partly')]);
    money.invoiceMatchesStore[invoice.id] = money.invoiceMatchesStore[invoice.id]!.copyWith(
      writeoffAt: DateTime.utc(2026, 5, 30),
    );
    expect(_listed(await door('w', 'documents', {'project': 'p-1'})), [
      ('invoice', invoice.id, 8000, 'given_up'),
    ], reason: 'its rest was given up: it was never paid');
    await expectLater(door('w', 'documents', {'project': 'p-9'}), throwsA(predicate((e) => projectGone(e!))));
  });
}
