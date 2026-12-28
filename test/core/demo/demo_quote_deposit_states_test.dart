// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the deposit of a quote says in the Demo between asked and paid, what stops the rest when the order shrank below
// it, and that nothing is asked while standalone invoices are off: each as the server answers.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _home = demoFirstSpaceId;
const _customer = 'demo-customer-lumi';
final _day = DateTime(2030);

/// The Demo's reference business and its accepted quote with a deposit.
class _Demo {
  _Demo._(this.fixture, this.quotes, this.orders, this.quoteId);

  final DemoFixture fixture;
  final FakeCustomerQuoteRepository quotes;
  final FakeCustomerOrderRepository orders;
  final String quoteId;

  /// The money of the business.
  DemoMoney get money => fixture.space(DemoSpaceKey.home).money;

  /// Opens the business as the app does.
  static Future<_Demo> open() async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final quotes = container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;
    final orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    return _Demo._(fixture, quotes, orders, (await quotes.quotes(_home)).singleWhere((q) => q.deposit != null).id);
  }

  /// The deposit that stands on the quote.
  Future<QuoteDeposit?> deposit() async => (await quotes.quote(_home, quoteId)).deposit;

  /// Gives the paid deposit back whole and asks 500.00 instead.
  Future<QuoteDeposit> askAgain() async {
    final invoice = money.invoices.firstWhere((i) => i.id == before);
    await money.standaloneInvoiceCommands.issueCreditNote(
      workspaceId: _home,
      invoiceId: invoice.id,
      requestId: 'given-back',
      lines: [for (final l in invoice.lines) (lineId: l.commercialLineId!, quantity: '1')],
    );
    final prepared = await prepare();
    await quotes.deposits.issue(_home, quoteId, draftRevision: prepared.draftRevision, requestId: 'again');
    return (await deposit())!;
  }

  /// The deposit invoice the quote starts with.
  String get before => money.standaloneInvoiceCommands.deposits.asked.first.invoiceId;

  /// Previews a deposit of 500.00.
  Future<QuoteConversionPrep> prepare() =>
      quotes.deposits.prepare(_home, quoteId, ask: const DepositAmount(50000), dueOn: _day);

  /// [cents] came in and are matched to the invoice of [deposit].
  Future<void> pay(QuoteDeposit deposit, int cents, MatchResolution resolution) => money.invoiceCommands.matchInvoice(
    invoiceId: deposit.invoiceId,
    paymentLedgerId: money.seedPayment(_customer, cents),
    resolution: resolution,
    // a part paid says why it is less
    note: resolution == MatchResolution.underAccepted ? 'first part' : '',
  );

  /// Switches the function [feature] of the business on or off.
  void turn(WorkspaceFeature feature, {required bool on}) {
    final spaces = fixture.space(DemoSpaceKey.home).workspaces.workspaces;
    final at = spaces.indexWhere((w) => w.id == _home);
    spaces[at] = spaces[at].copyWith(featureFlags: {...spaces[at].featureFlags, feature.dbKey: on});
  }
}

void main() {
  test('partly paid: what came in is taken off what is due, and the rest cannot be invoiced yet', () async {
    final demo = await _Demo.open();
    final asked = await demo.askAgain();
    expect((asked.state, asked.dueCents), (QuoteDepositState.unpaid, 50000));
    await demo.pay(asked, 20000, MatchResolution.underAccepted);
    final partly = (await demo.deposit())!;
    expect((partly.state, partly.amountCents, partly.dueCents, partly.paidOn), (QuoteDepositState.partly, 50000, 30000, null));
    final rest = await demo.quotes.prepareConversion(_home, demo.quoteId, serviceDate: _day, dueOn: _day);
    expect(rest.missing, ['deposit_unpaid']);

    await demo.pay(partly, 30000, MatchResolution.exact);
    expect((await demo.deposit())!.state, QuoteDepositState.paid);
  });

  test('a payment that waits for approval says so: still due, and the rest cannot be invoiced yet', () async {
    final demo = await _Demo.open();
    final asked = await demo.askAgain();
    demo.money.matchPolicyConfigured = true;
    await demo.pay(asked, 50000, MatchResolution.exact);
    final waiting = (await demo.deposit())!;
    expect((waiting.state, waiting.dueCents, waiting.paidOn), (QuoteDepositState.awaitingApproval, 50000, null));
    final rest = await demo.quotes.prepareConversion(_home, demo.quoteId, serviceDate: _day, dueOn: _day);
    expect(rest.missing, ['deposit_unpaid']);
  });

  test('an order is not amended below its paid deposit', () async {
    final demo = await _Demo.open();
    final orders = demo.orders;
    final made = await orders.fromQuote(_home, demo.quoteId);
    Future<void> confirm() async {
      final draft = (await orders.orderById(_home, made.orderId)).draft!;
      await orders.confirm(_home, made.orderId, revision: draft.revision, version: draft.draftVersion);
    }

    await confirm();
    await orders.amend(_home, made.orderId);
    final draft = (await orders.orderById(_home, made.orderId)).draft!;
    await orders.saveDraft(
      _home,
      orderId: made.orderId,
      expectedVersion: draft.draftVersion,
      input: const OrderDraftInput(
        subjectId: _customer,
        lines: [
          StandaloneLine(
            description: 'Fit-out of one office',
            quantity: '1',
            unitCode: 'unit',
            unitLabel: 'unit',
            unEceCode: 'C62',
            unitPrice: '500.00',
          ),
        ],
      ),
    );
    await expectLater(
      confirm(),
      throwsA(
        isA<OrderRefusal>()
            .having((r) => r.kind, 'kind', OrderRefusalKind.belowDeposits)
            .having((r) => r.missing, 'missing', ['52104']),
      ),
    );
  });

  for (final off in [WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.customerQuotes]) {
    test('while ${off.name} is off a deposit is neither checked nor issued', () async {
      final demo = await _Demo.open();
      await demo.askAgain();
      demo
        ..turn(off, on: false)
        ..quotes.mayIssue = () => false;
      // quotes need the standalone invoices: that they are off is said before the right, a deposit that stands and a
      // request that was answered
      final refused = throwsA(isA<QuoteRefusal>().having((r) => r.kind, 'kind', QuoteRefusalKind.featureOff));
      await expectLater(demo.prepare(), refused);
      await expectLater(demo.quotes.deposits.issue(_home, demo.quoteId, draftRevision: 1, requestId: 'again'), refused);
      demo.turn(off, on: true);
      await expectLater(
        demo.prepare(),
        throwsA(isA<QuoteRefusal>().having((r) => r.kind, 'kind', QuoteRefusalKind.notAllowed)),
      );
      expect((await demo.deposit())!.state, QuoteDepositState.unpaid, reason: 'what stands is still said');
    });
  }

  test('the quotes open with their paid deposit also when standalone invoices were switched off before', () async {
    final fixture = DemoFixture.build();
    final spaces = fixture.workspaces.workspaces;
    spaces[0] = spaces[0].copyWith(
      featureFlags: {...spaces[0].featureFlags, WorkspaceFeature.standaloneInvoicing.dbKey: false},
    );
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(_home);
    expect(quotes.singleWhere((q) => q.deposit != null).deposit!.state, QuoteDepositState.paid);
  });
}
