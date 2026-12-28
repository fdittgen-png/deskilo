// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposits of an order through its real page and the real form of its payment, over the app's own repository and a
// server that answers its calls: what the form shows is what it sends, a lost answer never makes a second payment, and
// the page offers each step only where it leads somewhere.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart' show invoicingReceivablesProvider;
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/order_deposit_server.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _issuer = {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances, WorkspacePermission.manageBillingCustomers};

/// The customer of the order as the business keeps them.
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, capacity: 'business', draft: BillingPartyDraft(company: 'Atelier Lumi'));

/// The unpaid deposit invoice i-2 as the pages of the invoices read it.
Receivable _invoice2({bool waits = false}) => Receivable(
  invoiceId: 'i-2',
  customerId: 'c-1',
  customerName: 'Atelier Lumi',
  number: 'A-2',
  currency: 'EUR',
  totalMinor: 20000,
  openMinor: 20000,
  issuedOn: DateTime(2026, 12, 20),
  stage: ReceivableStage.open,
  awaitingCustomerConfirmation: waits,
);

/// The deposit invoice [id] in the business's own list.
Invoice _listed(String id) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'c-1',
  number: 'A-${id.split('-').last}',
  issuedAt: DateTime(2026, 12, 20),
  title: 'Deposit',
  lines: const [InvoiceLine(label: 'Deposit', amountCents: 30000)],
  totalCents: 30000,
  currency: 'EUR',
  memberName: 'Atelier Lumi',
  memberAddress: '',
  workspaceName: 'Atelier',
  workspaceAddress: '',
  issuerName: 'Ada',
  signature: '',
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await _settle(tester);
}

/// Opens the page of the order of [server] for a person with [permissions] and the functions [on].
Future<void> _open(
  WidgetTester tester,
  OrderDepositServer server, {
  Set<WorkspacePermission> permissions = _issuer,
  Set<WorkspaceFeature> on = const {WorkspaceFeature.salesOrders, WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.invoiceCreditNotes},
  List<BillingParty> customers = const [_lumi],
  List<Receivable>? receivables = const [],
  List<Invoice> invoices = const [],
  Size size = const Size(1000, 2400),
  double textScale = 1,
}) async {
  Widget named(String page, GoRouterState state) => Text('$page ${state.uri}');
  final router = GoRouter(
    initialLocation: Routes.moneyOrder('o-1'),
    routes: [
      GoRoute(path: '/money/orders/:id', builder: (_, _) => const CustomerOrderScreen(orderId: 'o-1')),
      GoRoute(path: '/money/customers', builder: (_, state) => named('customer', state)),
      GoRoute(path: '/member/:id', builder: (_, state) => named('person', state)),
      GoRoute(path: '/invoices/:id', builder: (_, state) => named('invoice', state)),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(SupabaseCustomerOrderRepository(server.client)),
      billingCustomersReadableProvider.overrideWithValue(true),
      billingCustomersProvider.overrideWith((ref, _) async => customers),
      invoicingReceivablesProvider.overrideWithValue(receivables),
      invoicesProvider.overrideWith((ref) async => invoices),
      myPermissionsProvider.overrideWithValue(permissions),
      enabledFeaturesSyncProvider.overrideWithValue(on),
    ],
  );
  await _settle(tester);
}

/// Opens the form of a payment and waits for what the server says about the amount it proposes.
Future<void> _openForm(WidgetTester tester) async {
  await _tap(tester, 'order-record-payment');
  await _settle(tester);
}

/// Types [amount] and waits until it rests and is answered.
Future<void> _type(WidgetTester tester, String amount) async {
  await tester.enterText(find.descendant(of: _key('register-payment-amount'), matching: find.byType(EditableText)), amount);
  await _settle(tester);
}

/// What the amount field holds.
String _amount(WidgetTester tester) =>
    tester.widget<EditableText>(find.descendant(of: _key('register-payment-amount'), matching: find.byType(EditableText))).controller.text;

void main() {
  late OrderDepositServer server;
  setUp(
    () => server = OrderDepositServer()
      // a sixth of the amount is VAT, as at 20 %
      ..answers['order_payment_deposit_v1'] = ((body) => (200, {'state': 'made', 'vat_minor': (body['p_amount_minor']! as int) ~/ 6}))
      ..answers['record_order_payment_v1'] = (_) => (200, 'event-1'),
  );

  group('the form', () {
    testWidgets('sends the VAT it shows, and what the deposits hold already is not proposed again', (tester) async {
      server.payment = depositPayment(deposits: [depositRow('i-1')]);
      await _open(tester, server);
      await _openForm(tester);
      expect(_amount(tester), contains('900'), reason: '1,200.00 less the deposit of 300.00');
      await _type(tester, '300');
      expect(find.text(_en.orderDepositWillBeMade('€300.00', '€50.00')), findsOneWidget);
      await _tap(tester, 'register-payment-submit');
      final sent = server.sent('record_order_payment_v1').single;
      expect((sent['p_amount_cents'], sent['p_deposit_vat_minor']), (30000, 5000));
      expect(_key('register-payment-submit'), findsNothing, reason: 'the form is done');
    });

    testWidgets('asks again for the day typed, shows its VAT and records that day with it', (tester) async {
      server.answers['order_payment_deposit_v1'] = (body) =>
          (200, {'state': 'made', 'vat_minor': body['p_paid_on'] == '2026-05-04' ? 1000 : 1179});
      await _open(tester, server);
      await _openForm(tester);
      await _type(tester, '110');
      expect(find.text(_en.orderDepositWillBeMade('€110.00', '€11.79')), findsOneWidget);
      await tester.enterText(find.descendant(of: _key('register-payment-date'), matching: find.byType(EditableText)), '5/4/2026');
      await tester.pump();
      expect(_key('order-payment-deposit-made'), findsNothing, reason: 'the VAT of the other day is gone at once');
      await _settle(tester);
      expect(find.text(_en.orderDepositWillBeMade('€110.00', '€10.00')), findsOneWidget);
      expect(server.sent('order_payment_deposit_v1').last['p_paid_on'], '2026-05-04');
      await _tap(tester, 'register-payment-submit');
      final sent = server.sent('record_order_payment_v1').single;
      expect((sent['p_paid_on'], sent['p_deposit_vat_minor']), ('2026-05-04', 1000));
    });

    testWidgets('names the method of the payment in words', (tester) async {
      await _open(tester, server);
      await _openForm(tester);
      expect(find.text(_en.paymentMethodBankTransfer), findsOneWidget);
      expect(find.text('bankTransfer'), findsNothing);
    });

    testWidgets('sends no VAT where no deposit invoice is made', (tester) async {
      server.answers['order_payment_deposit_v1'] = (_) => (200, {'state': 'none'});
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      expect(server.sent('record_order_payment_v1').single.keys, isNot(contains('p_deposit_vat_minor')));
    });

    testWidgets('a VAT that changed keeps what was typed, shows the new one and sends that', (tester) async {
      await _open(tester, server);
      await _openForm(tester);
      await _type(tester, '300');
      server.answers
        ..['order_payment_deposit_v1'] = ((_) => (200, {'state': 'made', 'vat_minor': 1500}))
        ..['record_order_payment_v1'] = (body) =>
            body['p_deposit_vat_minor'] == 1500 ? (200, 'event-1') : refusal(DkCode.dkq02, details: {'vat_minor': 1500});
      await _tap(tester, 'register-payment-submit');
      expect(_amount(tester), '300');
      expect(_key('order-payment-deposit-changed'), findsOneWidget);
      expect(find.text(_en.orderDepositWillBeMade('€300.00', '€15.00')), findsOneWidget);
      await _tap(tester, 'register-payment-submit');
      expect(server.sent('record_order_payment_v1').map((b) => b['p_deposit_vat_minor']), [5000, 1500]);
      expect(_key('register-payment-submit'), findsNothing);
    });

    testWidgets('after a lost answer the same press sends the same payment', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => lostAnswer();
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderPaymentUnreached), findsOneWidget);
      server.answers['record_order_payment_v1'] = (_) => (200, 'event-1');
      await _tap(tester, 'register-payment-submit');
      final sent = server.sent('record_order_payment_v1');
      expect(sent, hasLength(2));
      expect(sent.first, sent.last);
    });

    testWidgets('a changed amount after a lost answer: the first payment may be recorded, and the order is read again', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => lostAnswer();
      await _open(tester, server);
      await _openForm(tester);
      await _type(tester, '300');
      await _tap(tester, 'register-payment-submit');
      // the first payment did arrive
      server
        ..payment = depositPayment(pending: 30000)
        ..answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkc15);
      await _type(tester, '400');
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderPaymentAlreadySent), findsOneWidget);
      expect(find.text(_en.claimRefusedRequestChanged), findsNothing, reason: 'the words of a member who declares payments');
      final reads = server.sent('customer_order_v1').length;
      await _tap(tester, 'register-payment-leave');
      expect(_key('register-payment-submit'), findsNothing);
      expect(server.sent('customer_order_v1').length, greaterThan(reads));
      expect(find.text(_en.orderAdvancePending('€300.00')), findsOneWidget);
      expect(find.text(_en.orderDepositWhenConfirmed), findsOneWidget);
    });

    testWidgets('a lost answer keeps the form unsure when the server stops the next press; the same payment is then done', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => lostAnswer();
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      // this press did nothing for certain, and says nothing of the first one
      server.answers['record_order_payment_v1'] = (_) => refusal(PgCode.queryCanceled, status: 500);
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderPaymentUnreached), findsOneWidget);
      expect(find.textContaining(_en.orderPaymentNotRecorded), findsNothing);
      expect(_key('register-payment-leave'), findsOneWidget);
      server.answers['record_order_payment_v1'] = (_) => (200, 'event-1');
      await _tap(tester, 'register-payment-submit');
      expect(_key('register-payment-submit'), findsNothing);
      final sent = server.sent('record_order_payment_v1');
      expect(sent, hasLength(3));
      expect(sent, everyElement(sent.first));
    });

    testWidgets('a definite refusal after a lost answer settles it: nothing was recorded', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => lostAnswer();
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkc18, details: '1000');
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderAdvanceTooHigh('€10.00')), findsOneWidget);
      expect(_key('register-payment-leave'), findsNothing);
      server.answers['record_order_payment_v1'] = (_) => refusal(PgCode.queryCanceled, status: 500);
      await _tap(tester, 'register-payment-submit');
      expect(find.textContaining(_en.orderPaymentNotRecorded), findsOneWidget);
      expect(_key('register-payment-leave'), findsNothing);
    });

    testWidgets('a request id that holds another payment settles nothing: the form stays unsure', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkc15);
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderPaymentAlreadySent), findsOneWidget);
      server.answers['record_order_payment_v1'] = (_) => refusal(PgCode.queryCanceled, status: 500);
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.orderPaymentUnreached), findsOneWidget);
      expect(_key('register-payment-leave'), findsOneWidget);
    });

    testWidgets('a day in a closed period of the books is said, and the form keeps what was typed', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkb08);
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      expect(find.text(_en.refusalBooksClosedPeriodDated), findsOneWidget);
      expect(_key('register-payment-submit'), findsOneWidget);
      expect(_key('register-payment-leave'), findsNothing);
    });

    testWidgets('a refusal for good offers no way out: nothing was recorded', (tester) async {
      server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkc18, details: '1000');
      await _open(tester, server);
      await _openForm(tester);
      await _tap(tester, 'register-payment-submit');
      expect(_key('register-payment-refused'), findsOneWidget);
      expect(_key('register-payment-leave'), findsNothing);
      // a refusal this app does not know: said as such, and never as an answer that was lost
      server.answers['record_order_payment_v1'] = (_) => refusal(PgCode.raiseException);
      await _tap(tester, 'register-payment-submit');
      expect(find.textContaining(_en.orderPaymentNotRecorded), findsOneWidget);
      expect(_key('register-payment-leave'), findsNothing);
    });
  });

  group('the page', () {
    testWidgets('asks for a deposit while quotes are switched off', (tester) async {
      await _open(tester, server);
      await _openForm(tester);
      expect(_key('register-payment-instead'), findsOneWidget);
      Navigator.of(tester.element(_key('register-payment-instead'))).pop();
      await _settle(tester);
      await _tap(tester, 'order-more');
      expect(_key('order-ask-deposit'), findsOneWidget);
    });

    testWidgets('does not ask for a deposit with itemised invoices off', (tester) async {
      server.payment = depositPayment(applies: false);
      await _open(tester, server, on: const {WorkspaceFeature.salesOrders, WorkspaceFeature.customerQuotes});
      await _openForm(tester);
      expect(_key('register-payment-submit'), findsOneWidget);
      expect(_key('register-payment-instead'), findsNothing);
      Navigator.of(tester.element(_key('register-payment-submit'))).pop();
      await _settle(tester);
      if (_key('order-more').evaluate().isNotEmpty) await _tap(tester, 'order-more');
      expect(_key('order-ask-deposit'), findsNothing);
    });

    testWidgets('names two deposits, the unpaid one, the missing one and the payment that waits', (tester) async {
      server.payment = depositPayment(
        deposits: [depositRow('i-1'), depositRow('i-2', amount: 20000, vat: 3333, due: 20000, fromPayment: false)],
        missing: [{'payment_id': 'p-3', 'amount_minor': 1000, 'missing': ['buyer_address']}],
        advance: 1000,
        pending: 500,
      );
      await _open(tester, server, receivables: [_invoice2()]);
      Finder within(String card, String words) => find.descendant(of: _key(card), matching: find.textContaining(words));
      expect(within('order-deposit-i-1', _en.orderDepositLine('€300.00', '€50.00')), findsOneWidget);
      expect(within('order-deposit-i-1', _en.quoteDepositPaid), findsOneWidget);
      expect(within('order-deposit-i-2', _en.orderDepositOpen('€200.00')), findsOneWidget);
      expect(within('order-deposit-missing-p-3', '€10.00'), findsOneWidget);
      expect(find.text(_en.orderAdvancePending('€5.00')), findsOneWidget);
      expect(find.text(_en.orderDepositUnpaidNamed('A-2', '€200.00')), findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('and the form of a payment fit a window of $width with larger text', (tester) async {
        server.payment = depositPayment(
          deposits: [depositRow('i-1'), depositRow('i-2')],
          missing: [{'payment_id': 'p-3', 'amount_minor': 1000, 'missing': ['buyer_address', 'seller_vat_id']}],
          advance: 1000,
          pending: 500,
        );
        await _open(tester, server, size: Size(width, 900), textScale: 1.3);
        await tester.ensureVisible(_key('order-deposit-make-p-3'));
        await _openForm(tester);
        expect(_key('order-payment-deposit-made'), findsOneWidget);
        await tester.ensureVisible(_key('register-payment-submit'));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a payment of the deposit that waits is said, and the same money is not asked for again', (tester) async {
      server.payment = depositPayment(deposits: [depositRow('i-2', amount: 20000, vat: 3333, due: 20000, fromPayment: false)]);
      await _open(tester, server, receivables: [_invoice2(waits: true)]);
      expect(find.text(_en.orderDepositPaymentWaits('A-2')), findsOneWidget);
      expect(find.descendant(of: _key('order-deposit-i-2'), matching: find.textContaining(_en.quoteDepositAwaiting)), findsOneWidget);
      expect(find.textContaining(_en.orderDepositOpen('€200.00')), findsNothing);
      expect(_key('order-record-payment'), findsNothing);
    });

    testWidgets('while it is not read whether a payment waits, the money is recorded on the page of the invoice', (tester) async {
      server.payment = depositPayment(deposits: [depositRow('i-2', due: 30000, fromPayment: false)]);
      await _open(tester, server, receivables: null, invoices: [_listed('i-2')]);
      await _tap(tester, 'order-record-payment');
      expect(find.text('invoice /invoices/i-2'), findsOneWidget);
    });

    testWidgets('makes the missing invoice: still missing, refused, unreached, then done', (tester) async {
      server.payment = depositPayment(
        missing: [{'payment_id': 'p-3', 'amount_minor': 30000, 'missing': ['buyer_address']}],
        advance: 30000,
      );
      await _open(tester, server);
      String said() => tester.widget<Text>(_key('order-deposit-refused')).data!;
      server.answers['make_order_deposit_v1'] = (_) => (200, {'state': 'missing', 'missing': ['buyer_address']});
      await _tap(tester, 'order-deposit-make-p-3');
      expect(said(), contains('The deposit invoice cannot be made yet'));
      server.answers['make_order_deposit_v1'] = (_) => refusal(DkCode.dkq03);
      await _tap(tester, 'order-deposit-make-p-3');
      expect(said(), isNot(contains('The deposit invoice cannot be made yet')));
      server.answers['make_order_deposit_v1'] = (_) => lostAnswer();
      await _tap(tester, 'order-deposit-make-p-3');
      expect(said(), _en.orderUnreached);
      server.answers['make_order_deposit_v1'] = (_) {
        server.payment = depositPayment(deposits: [depositRow('i-1')]);
        return (200, {'state': 'made', 'vat_minor': 5000});
      };
      await _tap(tester, 'order-deposit-make-p-3');
      expect(_key('order-deposit-refused'), findsNothing);
      expect(_key('order-deposit-missing-p-3'), findsNothing);
      expect(_key('order-deposit-i-1'), findsOneWidget);
      expect({for (final body in server.sent('make_order_deposit_v1')) body['p_payment_id']}, {'p-3'});
    });

    testWidgets('a cancelled order offers the credit note to who may issue', (tester) async {
      server
        ..status = 'cancelled'
        ..payment = depositPayment(deposits: [depositRow('i-1')], applies: false);
      await _open(tester, server, invoices: [_listed('i-1')]);
      expect(_key('order-deposits-stand'), findsOneWidget);
      expect(_key('order-deposit-credit-i-1'), findsOneWidget);
    });

    testWidgets('a cancelled order offers no credit note to who may only read', (tester) async {
      server
        ..status = 'cancelled'
        ..payment = depositPayment(deposits: [depositRow('i-1')], applies: false);
      await _open(tester, server, invoices: [_listed('i-1')], permissions: const {WorkspacePermission.viewFinances});
      expect(_key('order-deposits-stand'), findsOneWidget);
      expect(_key('order-deposit-credit-i-1'), findsNothing);
    });

    testWidgets('who may only read sees the deposits and no button', (tester) async {
      server.payment = depositPayment(
        deposits: [depositRow('i-2', due: 30000)],
        missing: [{'payment_id': 'p-3', 'amount_minor': 1000, 'missing': ['buyer_address', 'seller_vat_id']}],
        advance: 1000,
      );
      await _open(tester, server, permissions: const {WorkspacePermission.viewFinances});
      expect(_key('order-deposit-i-2'), findsOneWidget);
      for (final key in ['order-record-payment', 'order-deposit-make-p-3', 'order-deposit-complete-customer', 'order-deposit-complete-business', 'order-ask-deposit']) {
        expect(_key(key), findsNothing, reason: key);
      }
    });

    testWidgets('where the country knows no deposit invoice the form says so before the money is recorded', (tester) async {
      server
        ..payment = {...depositPayment(), 'deposits_apply': false, 'deposits_none_reason': 'country'}
        ..answers['order_payment_deposit_v1'] = (_) => (200, {'state': 'none'});
      await _open(tester, server);
      await _openForm(tester);
      expect(find.text(_en.orderAdvanceVatHint), findsOneWidget);
      expect(find.text(_en.orderAdvanceHint), findsNothing, reason: 'it stands in the place of the other words');
    });

    testWidgets('a business that owes no VAT on it is not told of any', (tester) async {
      server
        ..payment = {...depositPayment(), 'deposits_apply': false, 'deposits_none_reason': null}
        ..answers['order_payment_deposit_v1'] = (_) => (200, {'state': 'none'});
      await _open(tester, server);
      await _openForm(tester);
      expect(find.text(_en.orderAdvanceHint), findsOneWidget);
      expect(find.text(_en.orderAdvanceVatHint), findsNothing);
    });

    testWidgets('an older server shows the page of today and is asked nothing', (tester) async {
      server
        ..payment = {'state': 'none', 'advance_minor': 1000, 'advance_pending_minor': 500, 'advances': <Object?>[]}
        ..answers.remove('order_payment_deposit_v1');
      await _open(tester, server);
      expect(find.text(_en.orderAdvanceReceived('€10.00')), findsOneWidget);
      expect(find.text(_en.orderAdvancePending('€5.00')), findsOneWidget);
      expect(_key('order-deposits'), findsNothing);
      expect(_key('order-deposit-when-confirmed'), findsNothing);
      await _openForm(tester);
      expect(find.text(_en.orderAdvanceHint), findsOneWidget);
      await _tap(tester, 'register-payment-submit');
      expect(server.sent('order_payment_deposit_v1'), isEmpty);
      expect(server.sent('record_order_payment_v1').single.keys, isNot(contains('p_deposit_vat_minor')));
    });
  });

  group('"Complete the customer"', () {
    setUp(
      () => server
        ..payment = depositPayment(
          missing: [{'payment_id': 'p-3', 'amount_minor': 1000, 'missing': ['buyer_address']}],
          advance: 1000,
        )
        ..answers['order_payment_deposit_v1'] = (_) => (200, {'state': 'missing', 'missing': ['buyer_address']}),
    );

    testWidgets('opens the record of a customer of the business', (tester) async {
      await _open(tester, server);
      await _tap(tester, 'order-deposit-complete-customer');
      expect(find.text('customer /money/customers?customer=c-1'), findsOneWidget);
    });

    testWidgets('opens the page of a member who has no such record, also from the form', (tester) async {
      await _open(tester, server, customers: const []);
      await _openForm(tester);
      expect(_key('order-payment-deposit-missing'), findsOneWidget);
      await tester.tap(_key('order-deposit-complete-customer').last);
      await _settle(tester);
      expect(find.text('person /member/c-1'), findsOneWidget);
      expect(server.sent('record_order_payment_v1'), isEmpty);
    });
  });
}
