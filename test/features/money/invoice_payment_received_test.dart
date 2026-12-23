// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Payment received, from the invoice's page, against the Demo's own rules: whole, a part, too much, what waits for a
// second person, a refusal, and one request for one payment whatever happens to the answer.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show currentTestPeriod;
import '../../helpers/test_session.dart';

/// The Demo's command, watched: what was sent, an answer that gets lost after the payment was booked, a refusal, and
/// an answer that waits for a second person.
class _Commands extends DemoInvoiceCommands {
  _Commands(super.money);

  final sent = <InvoicePaymentRequest>[];
  bool loseAnswer = false, waits = false;
  Object? refuseWith;

  @override
  Future<InvoicePaymentTaken> takeInvoicePayment(InvoicePaymentRequest payment) async {
    sent.add(payment);
    if (refuseWith case final refusal?) Error.throwWithStackTrace(refusal, StackTrace.current);
    if (waits) {
      return InvoicePaymentTaken(
        invoiceId: payment.invoiceId,
        state: InvoicePaymentState.waiting,
        matchedCents: payment.amountCents,
        dueAfterCents: 0,
        excessCents: 0,
        waitingEventId: 'e1',
      );
    }
    final answer = await super.takeInvoicePayment(payment);
    if (loseAnswer) throw const JsonShapeException('rpc', 'state', 'String', 'null');
    return answer;
  }
}

/// The Demo's money with the watched command.
class _Money extends DemoMoney {
  _Money({super.events});

  @override
  late final _Commands invoiceCommands = _Commands(this);
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// Presses the control under [key], brought into sight first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

Future<void> _amount(WidgetTester tester, String text) async {
  await tester.enterText(_k('invoice-payment-amount'), text);
  await tester.pump();
}

/// The line that says what Save will do.
String? _outcome(WidgetTester tester) => tester.widget<Text>(_k('invoice-payment-outcome')).data;

void main() {
  late _Money money;
  late _Commands commands;
  late FakeEventRepository events;
  late TestSession session;

  setUp(() async {
    events = FakeEventRepository();
    session = TestSession();
    money = _Money(events: events);
    commands = money.invoiceCommands;
    await commands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: currentTestPeriod());
    final invoice = money.invoices.single.copyWith(id: 'open', memberId: 'customer', totalCents: 10000);
    money.invoices
      ..clear()
      ..add(invoice);
  });

  /// The invoice's page in a window of [size], opened at its form.
  Future<void> open(WidgetTester tester, {Size size = const Size(390, 1200), String language = 'en'}) async {
    await pumpApp(
      tester,
      const InvoicePage(invoiceId: 'open'),
      size: size,
      locale: Locale(language),
      overrides: [
        ...standardTestOverrides(money: money, events: events),
        session.override,
      ],
    );
    session.follow(ProviderScope.containerOf(tester.element(find.byType(InvoicePage))));
    await tester.pumpAndSettle();
    await _tap(tester, 'invoice-page-receive');
  }

  Future<void> save(WidgetTester tester) => _tap(tester, 'invoice-payment-save');

  testWidgets('whole: the form proposes what is due, today, and Save pays the invoice', (tester) async {
    await open(tester);
    expect(_outcome(tester), 'The invoice is paid');
    await _tap(tester, 'invoice-payment-way-cheque');
    await save(tester);
    final sent = commands.sent.single;
    final now = money.clock();
    expect((sent.amountCents, sent.paidOn, sent.method), (10000, DateTime(now.year, now.month, now.day), PaymentMethod.cheque));
    expect(find.text('Payment recorded · The invoice is paid'), findsOneWidget);
    expect(_k('invoice-payment-amount'), findsNothing);
    expect(_k('invoice-page-receive'), findsNothing, reason: 'nothing is due any more');
  });

  testWidgets('a part leaves the rest due, more stays a credit, and each is said while typing', (tester) async {
    await open(tester);
    await _amount(tester, '120');
    expect(_outcome(tester), '€20.00 stays as a credit of the customer');
    await _amount(tester, '40');
    expect(_outcome(tester), '€60.00 stays due');
    await save(tester);
    expect(find.text('Payment recorded · €60.00 stays due'), findsOneWidget);
    await _tap(tester, 'invoice-page-receive');
    expect(_outcome(tester), 'The invoice is paid');
    expect(find.descendant(of: _k('invoice-payment-amount'), matching: find.text('60.00')), findsOneWidget);
  });

  testWidgets('the way the invoice names is proposed, and a note goes with the payment', (tester) async {
    money.invoices.add(money.invoices.removeAt(0).copyWith(paymentMethod: PaymentMethod.card.wireName));
    await open(tester);
    await _tap(tester, 'invoice-payment-note-add');
    await tester.enterText(_k('invoice-payment-note'), 'No. 12');
    await save(tester);
    expect((commands.sent.single.method, commands.sent.single.note), (PaymentMethod.card, 'No. 12'));
  });

  testWidgets('nothing is sent without an amount above zero', (tester) async {
    await open(tester);
    await _amount(tester, '0');
    expect(_k('invoice-payment-outcome'), findsNothing);
    await save(tester);
    expect(commands.sent, isEmpty);
    expect(find.text('Enter an amount above zero.'), findsOneWidget);
  });

  testWidgets('a payment a second person decides is never called paid', (tester) async {
    commands.waits = true;
    await open(tester);
    await save(tester);
    expect(find.text('The payment is recorded and waits: a second person must still confirm it.'), findsOneWidget);
    expect(find.textContaining('is paid'), findsNothing);
  });

  testWidgets('a lost answer: Save sends the same request, and the amount cannot be changed', (tester) async {
    commands.loseAnswer = true;
    await open(tester);
    await _amount(tester, '40');
    await save(tester);
    expect(find.textContaining('it is recorded only once'), findsWidgets);
    await tester.tap(_k('invoice-payment-amount'), warnIfMissed: false);
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isFalse, reason: 'the entries rest');
    commands.loseAnswer = false;
    await save(tester);
    expect({for (final s in commands.sent) (s.requestId, s.amountCents)}, hasLength(1));
    expect(find.text('Payment recorded · €60.00 stays due'), findsOneWidget);
  });

  testWidgets('every refusal has its sentence and leaves the form with what was typed', (tester) async {
    await open(tester);
    await _amount(tester, '40');
    for (final (code, words) in [
      (DkCode.dkc17, 'Check the date and the way you paid'),
      (DkCode.dkc07, 'Enter an amount above zero.'),
      (DkCode.dkg30, 'This changed in the meantime.'),
      (DkCode.dkb02, 'This invoice can no longer be read.'),
      (DkCode.dki03, 'This changed in the meantime.'),
      (DkCode.dki04, 'This changed in the meantime.'),
      (DkCode.dki06, 'This changed in the meantime.'),
      (DkCode.dkc11, 'in another currency'),
      (DkCode.dkc06, 'already in another payment'),
      (DkCode.dkb08, 'closed period of the books'),
    ]) {
      commands.refuseWith = Refusal(code: code);
      await save(tester);
      expect(find.textContaining(words), findsOneWidget, reason: code);
      expect(_outcome(tester), '€60.00 stays due', reason: code);
    }
    commands.refuseWith = null;
    await save(tester);
    expect(find.text('Payment recorded · €60.00 stays due'), findsOneWidget);
  });

  testWidgets('without the right to issue invoices the page offers no payment', (tester) async {
    await pumpApp(
      tester,
      const InvoicePage(invoiceId: 'open'),
      overrides: [
        ...standardTestOverrides(
          money: money,
          events: events,
          workspace: FakeWorkspaceRepository.withWorkspace()
            ..myMember = FakeWorkspaceRepository.withWorkspace().myMember.copyWith(isOwner: false, isAdmin: false),
        ),
        session.override,
      ],
    );
    await tester.pumpAndSettle();
    expect(_k('invoice-page-receive'), findsNothing);
  });

  for (final (width, panel) in [(390.0, false), (768.0, true), (1440.0, true)]) {
    testWidgets('the form at ${width.toInt()} px, also with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, size: Size(width, 1000), language: 'de');
      await _tap(tester, 'invoice-payment-note-add');
      await tester.ensureVisible(_k('invoice-payment-note'));
      await tester.pumpAndSettle();
      final button = tester.getRect(_k('invoice-payment-save'));
      expect(button.bottom, lessThanOrEqualTo(1000));
      expect(button.left > width / 3, panel, reason: 'a panel stands at the side, a sheet over the whole width');
      expect(tester.takeException(), isNull);
    });
  }
}
