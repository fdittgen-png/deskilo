// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order of the Demo whose invoice was taken into a collective invoice, by the answers of the server (pgTAP 1527): it follows
// the collective invoice from unpaid over partly to paid, is as before once that one is void, takes no payment of its own, and
// its deposits and the figures of a project follow it too.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/domain/quote_deposit.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// State, paid, open and given up of the payment [p], in one line.
String _said(OrderPayment p) => '${p.state.name} ${p.paidMinor} ${p.openMinor} ${p.givenUpMinor}';

void main() {
  const home = demoFirstSpaceId;

  group('an order', () {
    late ProviderContainer container;
    late FakeCustomerOrderRepository orders;
    late DemoMoney money;
    late String customer;

    setUp(() async {
      final fixture = DemoFixture.build();
      container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
      money = fixture.space(DemoSpaceKey.home).money;
      customer = (await orders.orders(home)).orders.firstWhere((o) => o.subjectId != 'demo-customer-nordlicht').subjectId;
    });
    tearDown(() => container.dispose());

    /// A confirmed order over 100.00 with its VAT.
    Future<String> confirmed() async {
      final saved = await orders.saveDraft(
        home,
        input: OrderDraftInput(
          subjectId: customer,
          lines: const [
            StandaloneLine(
              description: 'Work',
              quantity: '1',
              unitCode: 'unit',
              unitLabel: 'unit',
              unEceCode: 'C62',
              unitPrice: '83.33',
            ),
          ],
        ),
      );
      await orders.confirm(home, saved.orderId, revision: saved.revision, version: saved.version);
      return saved.orderId;
    }

    /// Such an order with its invoice.
    Future<({String order, String invoice})> sale() async {
      final id = await confirmed();
      final today = money.standaloneInvoiceCommands.today;
      final prep = await orders.prepareInvoice(home, id, serviceDate: today, dueOn: today);
      final made = await orders.invoice(home, id, draftRevision: prep.draftRevision, requestId: 'final-$id');
      return (order: id, invoice: made.invoiceId);
    }

    /// The invoices [ids] taken into one collective invoice, by its id.
    Future<String> gather(List<String> ids) =>
        money.invoiceCommands.settleInvoices(workspaceId: home, memberId: customer, invoiceIds: ids);

    /// Money of the customer matched with the invoice [id].
    Future<void> pay(String id, int cents, MatchResolution resolution) => money.invoiceCommands.matchInvoice(
      invoiceId: id,
      paymentLedgerId: money.seedPayment(customer, cents),
      resolution: resolution,
      note: 'a part',
    );
    Future<OrderPayment> payment(String id) async => (await orders.orderById(home, id)).payment;
    String numberOf(String id) => money.invoices.firstWhere((i) => i.id == id).number;

    test('follows its collective invoice: unpaid, partly and never divided, then paid', () async {
      final a = await sale(), b = await sale();
      expect(_said(await payment(a.order)), 'unpaid 0 10000 0');
      expect((await payment(a.order)).collective, isNull);
      final all = await gather([a.invoice, b.invoice]);
      final taken = await payment(a.order);
      expect(_said(taken), 'unpaid 0 10000 0');
      expect((taken.invoiceId, taken.collective?.invoiceId, taken.collective?.number), (a.invoice, all, numberOf(all)));

      await pay(all, 5000, MatchResolution.underAccepted);
      for (final sold in [a, b]) {
        final partly = await payment(sold.order);
        expect((_said(partly), partly.amountsKnown), ('partly 0 10000 0', false));
      }
      await pay(all, 15000, MatchResolution.exact);
      expect(_said(await payment(a.order)), 'paid 10000 0 0');
      expect(_said(await payment(b.order)), 'paid 10000 0 0');
    });

    test('is as before once the collective invoice is void, and takes its own payment again', () async {
      final a = await sale(), b = await sale();
      final all = await gather([a.invoice, b.invoice]);
      await money.invoiceCommands.voidInvoice(all);
      final alone = await payment(a.order);
      expect((_said(alone), alone.collective), ('unpaid 0 10000 0', null));
      await pay(a.invoice, 10000, MatchResolution.exact);
      expect(_said(await payment(a.order)), 'paid 10000 0 0');
      expect(_said(await payment(b.order)), 'unpaid 0 10000 0');
    });

    test('in a collective invoice takes no payment: the refusal names that invoice', () async {
      final a = await sale(), b = await sale();
      final all = await gather([a.invoice, b.invoice]);
      final asked = orders.recordPayment(
        home,
        a.order,
        input: OrderPaymentInput(
          amountMinor: 1000,
          method: PaymentMethod.bankTransfer,
          paidOn: money.standaloneInvoiceCommands.today,
        ),
        requestId: 'too late',
      );
      await expectLater(
        asked,
        throwsA(
          isA<OrderRefusal>()
              .having((r) => r.kind, 'kind', OrderRefusalKind.collected)
              .having((r) => r.missing, 'missing', [numberOf(all)]),
        ),
      );
    });

    test('its deposit in a collective invoice is unpaid until that one is paid, then comes off the final invoice', () async {
      final id = await confirmed();
      final today = money.standaloneInvoiceCommands.today;
      final port = container.read(orderDepositPortProvider);
      final prep = await port.prepare(home, id, ask: const DepositShare(30), dueOn: today);
      final asked = await port.issue(home, id, draftRevision: prep.draftRevision, requestId: 'ask');
      final other = await sale();
      final all = await gather([asked.invoiceId, other.invoice]);

      final waits = (await payment(id)).deposits!.standing.single;
      expect((waits.dueMinor, waits.collective?.invoiceId), (3000, all));
      await expectLater(
        port.prepare(home, id, ask: const DepositShare(10), dueOn: today),
        throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', [numberOf(all), '3000'])),
        reason: 'its money is recorded on the collective invoice',
      );
      expect((await orders.prepareInvoice(home, id, serviceDate: today, dueOn: today)).missing, ['deposit_unpaid']);

      await pay(all, 13000, MatchResolution.exact);
      expect((await payment(id)).deposits!.standing.single.dueMinor, 0);
      final last = await orders.prepareInvoice(home, id, serviceDate: today, dueOn: today);
      expect(last.missing, isEmpty);
      final made = await orders.invoice(home, id, draftRevision: last.draftRevision, requestId: 'final');
      expect(money.invoices.firstWhere((i) => i.id == made.invoiceId).totalCents, 7000);
    });
  });

  test('a project keeps the sale of an invoice in a collective one, and follows its payment', () async {
    final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
    final door = demoProjects(() => money.standaloneInvoiceCommands, FakePurchaseRepository.new);
    await door('w', 'create', {
      'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
      'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
    });

    /// An hour of [id] at 80.00, invoiced.
    Future<String> work(String id) async {
      await door('w', 'add', {
        'id': id, 'project': 'p-1', 'kind': 'Time', 'label': 'Design', 'day': '2026-05-13', 'minutes': 60, 'sell': '80', //
      });
      final draft = (await door('w', 'invoice', {'project': 'p-1'}))['draft_id']! as String;
      final issued = await money.standaloneInvoiceCommands.issue(
        workspaceId: 'w',
        draftId: draft,
        revision: money.standaloneInvoiceCommands.drafts[draft]!.revision,
        requestId: 'issue-$id',
      );
      return issued.invoiceId;
    }

    /// Its sales that are invoiced and paid, what is unpaid, and the states of its invoices.
    Future<Object> says() async {
      final seen = await door('w', 'overview', {'project': 'p-1'});
      final sales = seen['sales']! as Map;
      final rows = ((await door('w', 'documents', {'project': 'p-1'}))['documents']! as List).cast<ProjectRow>();
      return '${sales['invoiced']} ${sales['paid']} ${seen['unpaid']} ${rows.map((r) => r['state']).join(' ')}';
    }

    final all = await money.invoiceCommands.settleInvoices(
      workspaceId: 'w',
      memberId: 'c-1',
      invoiceIds: [await work('e-1'), await work('e-2')],
    );
    expect(await says(), '16000 0 19200 unpaid unpaid');
    Future<void> pay(int cents, MatchResolution resolution) => money.invoiceCommands.matchInvoice(
      invoiceId: all,
      paymentLedgerId: money.seedPayment('c-1', cents),
      resolution: resolution,
      note: 'a part',
    );
    await pay(9200, MatchResolution.underAccepted);
    expect(await says(), '16000 0 19200 partly partly');
    await pay(10000, MatchResolution.exact);
    expect(await says(), '0 16000 0 paid paid');
  });
}
