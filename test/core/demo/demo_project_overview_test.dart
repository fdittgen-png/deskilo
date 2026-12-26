// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a project of the Demo stands, in the server's rules: its sales by how far they are, from planned over the draft
// and the invoice to the payment, what is unpaid with VAT, the next event, and cost and margin for whoever manages
// purchases.
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoKesslerPrinter;
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

/// The day the Demo stands on, and the one after it.
const _today = '2026-05-13', _tomorrow = '2026-05-14';

/// One project of one business over a money store of its own. The business charges 20 % VAT.
class _Desk {
  final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
  late final door = demoProjects(() => money.standaloneInvoiceCommands, FakePurchaseRepository.new);

  /// Makes the project, with the budgets [more] gives it.
  Future<void> start([ProjectRow more = const {}]) => door('w', 'create', {
    'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null, ...more,
  });

  /// Records an hour at 80.00 of today, unless [more] says otherwise.
  Future<void> work(String id, [ProjectRow more = const {}]) => door('w', 'add', {
    'id': id, 'project': 'p-1', 'kind': 'Time', 'label': 'Design', 'day': _today, 'minutes': 60, 'sell': '80', ...more,
  });

  /// Puts everything open on a draft and answers its id.
  Future<String> draft() async => (await door('w', 'invoice', {'project': 'p-1'}))['draft_id']! as String;

  /// Issues [draft] and answers the invoice it became.
  Future<Invoice> issue(String draft) async {
    final issued = await money.standaloneInvoiceCommands.issue(
      workspaceId: 'w',
      draftId: draft,
      revision: money.standaloneInvoiceCommands.drafts[draft]!.revision,
      requestId: 'issue-$draft',
    );
    return money.invoices.firstWhere((i) => i.id == issued.invoiceId);
  }

  /// Matches a transfer of [cents] to [invoice].
  Future<void> pay(Invoice invoice, int cents, MatchResolution resolution) async {
    final id = 'ledger-${money.ledger.length}';
    money.ledger.add(LedgerEntry(
      id: id,
      memberId: invoice.memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: cents,
      description: 'Transfer',
      period: '2026-05',
      createdAt: money.clock(),
      occurredOn: money.clock(),
    ));
    await money.invoiceCommands
        .matchInvoice(invoiceId: invoice.id, paymentLedgerId: id, resolution: resolution, note: 'note', amountCents: cents);
  }

  /// Credits [quantity] of the first line of [invoice].
  Future<void> credit(Invoice invoice, String quantity) => money.standaloneInvoiceCommands.issueCreditNote(
    workspaceId: 'w',
    invoiceId: invoice.id,
    requestId: 'credit-${money.invoices.length}',
    lines: [(lineId: creditableLines(invoice, money.invoices).first.lineId, quantity: quantity)],
  );

  /// Where the project stands.
  Future<ProjectRow> overview() => door('w', 'overview', {'project': 'p-1'});

  /// What the overview says under [key].
  Future<Object?> says(String key) async => (await overview())[key];
}

/// The sales of a project: nothing, but for the amounts given.
ProjectRow _sales({int planned = 0, int ready = 0, int inReview = 0, int invoiced = 0, int paid = 0}) =>
    {'planned': planned, 'ready': ready, 'in_review': inReview, 'invoiced': invoiced, 'paid': paid};

void main() {
  test('a project without work: every sum is 0, what nobody planned has no key; an unknown one is refused', () async {
    final desk = _Desk();
    await desk.start();
    expect(await desk.overview(), {
      'minutes_posted': 0, 'sales': _sales(), 'unpaid': 0, 'cost': 0, 'costs_with_vat': 0, 'margin': 0, //
    });
    await expectLater(desk.door('w', 'overview', {'project': 'p-9'}), throwsA(predicate((e) => projectGone(e!))));
  });

  test('16 h at 80.00 that cost 52.50 an hour: 1,280.00 of sales, 840.00 of cost, 440.00 of margin', () async {
    final desk = _Desk();
    await desk.start({'hours': 20, 'budget': '1279.99', 'cost_budget': '840'});
    await desk.work('t-1', {'minutes': 960, 'supplier': 's-1', 'cost_net': '52.50'});
    final before = {
      'hours_planned': 20, 'minutes_posted': 960, 'sales_budget': 127999, 'budget_state': 'over', //
      'sales': _sales(ready: 128000), 'unpaid': 0,
      'cost_budget': 84000, 'cost': 84000, 'costs_with_vat': 0, 'margin': 44000, 'cost_state': 'within',
    };
    expect(await desk.overview(), before);

    await desk.work('s-1', {'kind': 'Sale', 'day': _tomorrow, 'minutes': 1, 'sell': '500', 'supplier': 's-1', 'cost_net': '100'});
    await desk.work('t-9', {'day': _tomorrow, 'supplier': 's-1', 'cost_net': '50'});
    expect(await desk.overview(), {...before, 'sales': _sales(ready: 128000, planned: 58000)}, reason: 'planned, and no more');

    await desk.work('b-1', {'kind': 'Purchase', 'minutes': 1, 'sell': null, 'supplier': 's-1', 'cost_net': '0.01'});
    expect([await desk.says('cost'), await desk.says('cost_state')], [84001, 'over']);

    await desk.work('t-2', {'supplier': 's-1', 'cost': '60'});
    final after = await desk.overview();
    expect([after['costs_with_vat'], after['cost'], after.containsKey('margin')], [1, 84001, false],
        reason: 'a cost typed with VAT stands in no sum and takes the margin away');
  });

  test('sales go from open over the draft and the invoice to paid; unpaid includes the VAT', () async {
    final desk = _Desk();
    await desk.start({'budget': '200'});
    await desk.work('t-1');
    expect([await desk.says('sales'), await desk.says('unpaid')], [_sales(ready: 8000), 0]);

    final draft = await desk.draft();
    expect([await desk.says('sales'), await desk.says('unpaid')], [_sales(inReview: 8000), 0]);

    final invoice = await desk.issue(draft);
    expect([await desk.says('sales'), await desk.says('unpaid')], [_sales(invoiced: 8000), 9600]);

    await desk.pay(invoice, 2000, MatchResolution.underAccepted);
    expect([await desk.says('sales'), await desk.says('unpaid')], [_sales(invoiced: 8000), 7600]);

    await desk.pay(invoice, 7600, MatchResolution.exact);
    await desk.work('t-2');
    expect([await desk.says('sales'), await desk.says('unpaid')], [_sales(paid: 8000, ready: 8000), 0]);
    expect(await desk.says('budget_state'), 'within');
  });

  test('work on a voided invoice is in no figure and counted apart', () async {
    final desk = _Desk();
    await desk.start();
    await desk.work('t-1');
    await desk.work('t-2');
    final invoice = await desk.issue(await desk.draft());
    await desk.money.invoiceCommands.voidInvoice(invoice.id);
    expect(
      [await desk.says('on_void_invoice'), await desk.says('sales'), await desk.says('unpaid'), await desk.says('minutes_posted')],
      [2, _sales(), 0, 120],
    );
  });

  test('credited in part the work stays invoiced; credited in full it is counted apart', () async {
    final desk = _Desk();
    await desk.start();
    await desk.work('t-1');
    final invoice = await desk.issue(await desk.draft());
    await desk.credit(invoice, '0.5');
    var seen = await desk.overview();
    expect([seen['sales'], seen['unpaid'], seen['on_void_invoice']], [_sales(invoiced: 8000), 4800, null]);
    await desk.credit(invoice, '0.5');
    seen = await desk.overview();
    expect([seen['sales'], seen['unpaid'], seen['on_void_invoice']], [_sales(), 0, 1]);
  });

  test('each amount is rounded once, as its line on the invoice is', () async {
    final desk = _Desk();
    await desk.start();
    for (final minutes in [20, 50, 7, 1]) {
      await desk.work('t-$minutes', {'minutes': minutes, 'sell': '33.33'});
    }
    final ready = (await desk.overview())['sales'];
    final invoice = await desk.issue(await desk.draft());
    expect(ready, _sales(ready: invoice.vatTotals.single.netCents));
  });

  test('the next event is the first one still to come, not the one that was', () async {
    final desk = _Desk();
    await desk.start();
    for (final (id, day, at) in [
      ('e-1', '2026-05-12', '2026-05-12T08:00:00Z'),
      ('e-2', '2026-05-16', '2026-05-16T08:00:00Z'),
      ('e-3', '2026-05-15', '2026-05-15T08:00:00Z'),
    ]) {
      await desk.work(id, {'kind': 'Event', 'label': 'Visit $id', 'day': day, 'at_time': at, 'minutes': 45, 'sell': null});
    }
    expect(await desk.says('next'), {
      'id': 'e-3', 'label': 'Visit e-3', 'day': '2026-05-15', 'at_time': '2026-05-15T08:00:00Z', 'minutes': 45, //
    });
  });

  test('a done event is not the next; one without an hour is it for its whole day, before the hours of that day', () async {
    final desk = _Desk();
    await desk.start();
    for (final (id, day, at, worker) in [
      ('e-1', '2026-05-12', null, null),
      ('e-2', _today, null, 'm-1'),
      ('e-3', _tomorrow, '${_tomorrow}T08:00:00Z', 'm-2'),
      ('e-4', _tomorrow, null, null),
    ]) {
      await desk.work(id, {'kind': 'Event', 'label': id, 'day': day, 'at_time': at, 'sell': null, 'worker': worker});
    }
    expect(await desk.says('next'), {'id': 'e-2', 'label': 'e-2', 'day': _today, 'minutes': 60, 'worker': 'm-1'});
    await desk.door('w', 'done', {'project': 'p-1', 'id': 'e-2'});
    expect(await desk.says('next'), {'id': 'e-4', 'label': 'e-4', 'day': _tomorrow, 'minutes': 60});
    await desk.door('w', 'done', {'project': 'p-1', 'id': 'e-4'});
    expect((await desk.says('next') as Map?)?['worker'], 'm-2');
  });

  test('the freelancer buys from the printer its project names', () {
    final stores = DemoFixture.build().stores.at(DemoSpaceKey.freelancer);
    expect(stores.buying.suppliers.suppliers.map((s) => s.id), [demoKesslerPrinter.id]);
  });

  test('the freelancer\'s own project has something to say in every figure, and no cost for who does not buy', () async {
    const w = demoFreelancerSpaceId, website = {'project': 'kessler-project-website'};
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.member);
    await visit.openSpace(demoFreelancerSpaceId);
    final door = owner.read(projectCommandProvider);
    final seen = await door(w, 'overview', website);
    expect(
      [for (final k in ['hours_planned', 'minutes_posted', 'sales_budget', 'budget_state', 'sales', 'unpaid']) seen[k]],
      [20, 120, 200000, 'within', _sales(planned: 27000, ready: 30000), 0],
    );
    expect(seen['orders'], {'ordered': 150000, 'invoiced': 150000, 'paid': 150000});
    expect(
      [seen['cost'], seen['costs_with_vat'], seen['margin']],
      [14500, 0, 165500],
      reason: 'the proofs and the bill of the purchase order; the work and the order, less both',
    );
    expect((seen['next']! as Map)['label'], 'Review');

    final entries = ((await door(w, 'list', const {}))['entries']! as List).cast<ProjectRow>();
    expect(entries.singleWhere((e) => e['kind'] == 'Purchase')['supplier'], demoKesslerPrinter.id);

    final seller = await visit.lookAs(
      DemoPersona.member,
      more: [myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices})],
    );
    await visit.openSpace(demoFreelancerSpaceId);
    final narrow = seller.read(projectCommandProvider);
    final less = await narrow(w, 'overview', website);
    expect(less.keys.where((k) => k.contains('cost') || k == 'margin'), isEmpty);
    expect(less['sales'], seen['sales']);
    final shown = ((await narrow(w, 'list', const {}))['entries']! as List).cast<ProjectRow>();
    expect(shown.map((e) => e['kind']), isNot(contains('Purchase')), reason: 'what was bought is not theirs to see');
    expect(shown.expand((e) => e.keys), isNot(anyElement(isIn(['supplier', 'cost', 'cost_net', 'bill']))));
  });

  test('who does not buy invoices no work of a supplier', () async {
    final visit = DemoVisit();
    final seller = await visit.lookAs(
      DemoPersona.owner,
      more: [myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices})],
    );
    final door = seller.read(projectCommandProvider);
    await door('w', 'create', {
      'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
      'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
    });
    await door('w', 'add', {
      'id': 't-1', 'project': 'p-1', 'kind': 'Time', 'label': 'Design', 'day': _today, 'minutes': 60, 'sell': '80', //
      'supplier': 's-1', 'cost_net': '50',
    });
    await expectLater(
      door('w', 'invoice', {'project': 'p-1'}),
      throwsA(predicate((e) => serverErrorCode(e!) != null && projectRefusalOf(e)?.reason == 'none_open')),
    );
  });
}
