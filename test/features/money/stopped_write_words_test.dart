// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Issuing, marking, regrouping while the server is too slow: it stopped and undid everything, so every surface says
// that nothing was saved, none offers to look for a document that cannot exist, and a next tap sends the same request.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/customer_order_commands.dart';
import 'package:deskilo/features/money/application/customer_quote_commands.dart';
import 'package:deskilo/features/money/application/invoice_action.dart';
import 'package:deskilo/features/money/application/issue_invoice.dart';
import 'package:deskilo/features/money/application/issue_month.dart';
import 'package:deskilo/features/money/application/issue_standalone_invoice.dart';
import 'package:deskilo/features/money/application/settle_invoices.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/credit_note_goods.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/goods_with_customer.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_result.dart';
import 'package:deskilo/features/money/presentation/screens/invoicing_wizard_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_issue_runner.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_receipt_action_runner.dart';
import 'package:deskilo/features/money/presentation/widgets/settlement_sheet.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;

const _tooSlow = 'The server was too slow and stopped. Nothing was saved. Try again.';
const _stopped = PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);
const _gone = PostgrestException(message: 'terminating connection due to administrator command', code: PgCode.adminShutdown);

/// Receipted acts of a server that is too slow while [slow]: it undoes everything it began.
class _Slow extends FakeInvoiceActionCommands {
  // ignore: use_super_parameters
  _Slow(DemoMoney repo) : super(repo);

  bool slow = true;

  /// What it answers while [slow].
  PostgrestException answer = _stopped;

  /// The request ids received, in order.
  final sent = <String>[];

  void _take(String requestId) {
    sent.add(requestId);
    if (slow) throw answer;
  }

  @override
  Future<String> createInvoiceOnce(InvoiceIssueCommand c) async {
    _take(c.requestId);
    return super.createInvoiceOnce(c);
  }

  @override
  Future<void> voidInvoice(String invoiceId, {required String requestId, String reason = '', GoodsAnswers? goods, CreditGoodsAnswers? creditGoods}) async {
    _take(requestId);
    return super.voidInvoice(invoiceId, requestId: requestId, reason: reason, goods: goods, creditGoods: creditGoods);
  }

  @override
  Future<String> settleInvoicesOnce({
    required String workspaceId,
    required String memberId,
    required List<String> invoiceIds,
    required String requestId,
    String note = '',
  }) async {
    _take(requestId);
    return super.settleInvoicesOnce(
      workspaceId: workspaceId,
      memberId: memberId,
      invoiceIds: invoiceIds,
      requestId: requestId,
      note: note,
    );
  }
}

/// Reads the server stops: the list of invoices, and the receipt of a request.
class _SlowReads extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _SlowReads(DemoMoney repo) : super(repo);

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async => throw _stopped;

  @override
  Future<CommandReceipt> invoiceCommandOutcome({required String workspaceId, required String requestId}) async =>
      throw _stopped;
}

/// Quotes whose invoice the server stops; [reads] counts the looks for one.
class _SlowQuotes implements CustomerQuoteRepository {
  int reads = 0;

  @override
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async => throw _stopped;

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    reads++;
    throw _stopped;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Orders whose invoice the server stops; [reads] counts the looks for one.
class _SlowOrders implements CustomerOrderRepository {
  int reads = 0;

  @override
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async => throw _stopped;

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async {
    reads++;
    throw _stopped;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Standalone commands of a test that only looks.
class _NoStandalone implements StandaloneInvoiceCommands {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Enough frames for a sheet, a menu or a notice to arrive.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  late DemoMoney money;
  late _Slow actions;

  setUp(() async {
    money = await seededMoney(matched: false);
    actions = _Slow(money);
  });

  /// A button that runs [act], over the money of the test.
  Future<void> pumpAct(WidgetTester tester, Future<void> Function(BuildContext context, WidgetRef ref) act) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) => TextButton(onPressed: () => act(context, ref), child: const Text('go')),
        ),
      ),
      size: const Size(800, 1400),
      overrides: [
        ...standardTestOverrides(money: money, invoiceActions: actions),
      ],
    );
    await _frames(tester);
  }

  testWidgets('issuing an invoice: the sentence, no question about an unknown outcome', (tester) async {
    bool? issued;
    await pumpAct(tester, (context, ref) async {
      issued = await runInvoiceIssue(
        context,
        InvoiceIssuance(money.invoiceCommands, money.invoiceQueries, actions),
        const InvoiceIssueAttempt(
          workspaceId: 'ws-1',
          memberId: 'member-1',
          period: '2026-08',
          requestId: 'req-1',
          direct: true,
        ),
      );
    });
    await tester.tap(find.text('go'));
    await _frames(tester);
    expect(find.text('Outcome unknown'), findsNothing);
    expect(find.text(_tooSlow), findsOneWidget);
    expect(issued, isFalse);
    expect(actions.sent, ['req-1'], reason: 'the app never sends it again by itself');
  });

  testWidgets('marking an invoice erroneous: the sentence, no question about an unknown outcome', (tester) async {
    bool? marked;
    await pumpAct(tester, (context, ref) async {
      marked = await runInvoiceReceiptAction(
        context,
        InvoiceReceiptActions(actions, money.invoiceQueries),
        InvoiceActionAttempt(
          workspaceId: 'ws-1',
          invoiceId: money.invoices.single.id,
          kind: InvoiceActionKind.voidInvoice,
          requestId: 'req-1',
        ),
        successText: 'marked',
        failureText: 'failed',
      );
    });
    await tester.tap(find.text('go'));
    await _frames(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_tooSlow), findsOneWidget);
    expect(marked, isFalse);
    expect(actions.sent, ['req-1']);
  });

  testWidgets('the wizard names the customer and says it; the next tap sends the same request', (tester) async {
    await pumpApp(
      tester,
      const InvoicingWizardScreen(initialRun: WizardRun.startOfMonth),
      size: const Size(800, 1600),
      overrides: [
        ...standardTestOverrides(money: money, invoiceActions: actions),
      ],
    );
    await _frames(tester);
    await tester.ensureVisible(_key('wizard-step-issue'));
    await tester.tap(_key('wizard-step-issue'));
    await _frames(tester);
    await tester.tap(_key('wizard-issue-all'));
    await _frames(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining(_tooSlow), findsOneWidget);
    expect(actions.sent, hasLength(1));
    actions.slow = false;
    await tester.tap(_key('wizard-issue-all'));
    await _frames(tester);
    expect(actions.sent, hasLength(2));
    expect(actions.sent.last, actions.sent.first);
    expect(_key('wizard-issued-member-1'), findsOneWidget);
  });

  testWidgets('the wizard after a lost answer: a stopped next tap is still unknown, never that nothing was saved', (tester) async {
    actions.answer = _gone;
    await pumpApp(
      tester,
      const InvoicingWizardScreen(initialRun: WizardRun.startOfMonth),
      size: const Size(800, 1600),
      overrides: [
        ...standardTestOverrides(money: money, invoiceActions: actions),
      ],
    );
    await _frames(tester);
    await tester.ensureVisible(_key('wizard-step-issue'));
    await tester.tap(_key('wizard-step-issue'));
    await _frames(tester);
    for (final answer in [_gone, _stopped]) {
      actions.answer = answer;
      await tester.tap(_key('wizard-issue-all'));
      await _frames(tester);
      expect(_key('invoice-action-check-again'), findsOneWidget, reason: '${answer.code}: it is looked for');
      await tester.tap(_key('invoice-action-unknown-close'));
      await _frames(tester);
      expect(find.textContaining('Nothing was saved'), findsNothing, reason: answer.code);
      await tester.pump(const Duration(seconds: 10));
      await _frames(tester);
    }
    expect(actions.sent, hasLength(2));
    expect(actions.sent.last, actions.sent.first);
  });

  testWidgets('regrouping after a lost answer: a stopped next tap is still unknown, never that nothing was saved', (tester) async {
    final first = money.invoices.single;
    money.invoices
      ..clear()
      ..addAll([
        first.copyWith(id: 'inv-a', number: 'A-1', totalCents: 3000),
        first.copyWith(id: 'inv-b', number: 'B-1', totalCents: 2000),
      ]);
    await pumpAct(tester, showSettlementSheet);
    await tester.tap(find.text('go'));
    await _frames(tester);
    await tester.tap(_key('settlement-member'));
    await _frames(tester);
    await tester.tap(find.byType(DropdownMenuItem<String>).last);
    await _frames(tester);
    await tester.tap(_key('settlement-pick-inv-a'));
    await tester.tap(_key('settlement-pick-inv-b'));
    await _frames(tester);
    await tester.tap(_key('wizard-next'));
    await _frames(tester);
    for (final answer in [_gone, _stopped]) {
      actions.answer = answer;
      await tester.tap(_key('settlement-submit'));
      await _frames(tester);
      expect(_key('invoice-action-check-again'), findsOneWidget, reason: '${answer.code}: it is looked for');
      await tester.tap(_key('invoice-action-unknown-close'));
      await _frames(tester);
      expect(find.textContaining('Nothing was saved'), findsNothing, reason: answer.code);
      await tester.pump(const Duration(seconds: 10));
      await _frames(tester);
    }
    expect(actions.sent, hasLength(2));
    expect(actions.sent.last, actions.sent.first);
  });

  testWidgets('regrouping invoices: the sentence, the choice kept, the next tap sends the same request', (tester) async {
    final first = money.invoices.single;
    money.invoices
      ..clear()
      ..addAll([
        first.copyWith(id: 'inv-a', number: 'A-1', totalCents: 3000),
        first.copyWith(id: 'inv-b', number: 'B-1', totalCents: 2000),
      ]);
    await pumpAct(tester, showSettlementSheet);
    await tester.tap(find.text('go'));
    await _frames(tester);
    await tester.tap(_key('settlement-member'));
    await _frames(tester);
    await tester.tap(find.byType(DropdownMenuItem<String>).last);
    await _frames(tester);
    await tester.tap(_key('settlement-pick-inv-a'));
    await tester.tap(_key('settlement-pick-inv-b'));
    await _frames(tester);
    await tester.tap(_key('wizard-next'));
    await _frames(tester);
    await tester.tap(_key('settlement-submit'));
    await _frames(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_tooSlow), findsOneWidget);
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
    // the notice lies over the button until it leaves
    await tester.pump(const Duration(seconds: 10));
    await _frames(tester);
    actions.slow = false;
    await tester.tap(_key('settlement-submit'));
    await _frames(tester);
    expect(actions.sent, hasLength(2));
    expect(actions.sent.last, actions.sent.first);
    expect(_key('settlement-submit'), findsNothing, reason: 'regrouped, the assistant is left');
  });

  test('regrouping that went through, whose number could not be read, never says that nothing was saved', () async {
    actions.slow = false;
    final first = money.invoices.single;
    money.invoices.add(first.copyWith(id: 'inv-b', number: 'B-1'));
    final outcome = await Settlements(actions, _SlowReads(money)).settle(
      SettleAttempt(
        workspaceId: 'ws-1',
        memberId: 'member-1',
        invoiceIds: [first.id, 'inv-b'],
        requestId: 'req-1',
      ),
    );
    expect(money.settlements, hasLength(1), reason: 'the regrouping was made');
    expect(outcome, isA<CommandUnreached<String>>().having((u) => u.nothingDone, 'nothing done', isFalse));
  });

  test('a look the server stopped leaves the write unknown, in each command that looks', () async {
    const lost = CommandUnreached<String>(Defect('lost'));
    final reads = _SlowReads(money);
    final issuance = InvoiceIssuance(money.invoiceCommands, reads, actions);
    final looks = <String, CommandOutcome<Object?>>{
      'issue, by the list': await issuance.look(
        const InvoiceIssueAttempt(workspaceId: 'ws-1', memberId: 'member-1', period: '2026-08'),
        lost,
      ),
      'issue, by the receipt': await issuance.look(
        const InvoiceIssueAttempt(
          workspaceId: 'ws-1',
          memberId: 'member-1',
          period: '2026-08',
          requestId: 'req-1',
          direct: true,
        ),
        lost,
      ),
      'action': await InvoiceReceiptActions(actions, reads).look(
        const InvoiceActionAttempt(
          workspaceId: 'ws-1',
          invoiceId: 'inv-1',
          kind: InvoiceActionKind.voidInvoice,
          requestId: 'req-1',
        ),
        const CommandUnreached<void>(Defect('lost')),
      ),
      'regrouping': await Settlements(actions, reads).look(
        const SettleAttempt(workspaceId: 'ws-1', memberId: 'member-1', invoiceIds: ['a', 'b'], requestId: 'req-1'),
        lost,
      ),
      'standalone': await StandaloneIssuance(_NoStandalone(), reads).look(
        const StandaloneIssueAttempt(workspaceId: 'ws-1', draftId: 'd-1', revision: 1, requestId: 'req-1'),
        const CommandUnreached<StandaloneIssued>(Defect('lost')),
      ),
    };
    for (final MapEntry(key: command, value: look) in looks.entries) {
      expect(look, isA<CommandUnreached<Object?>>().having((u) => u.nothingDone, 'nothing done', isFalse), reason: command);
    }
  });

  test('the invoice of a quote or an order the server stopped is not looked for: there is none', () async {
    final quotes = _SlowQuotes();
    final orders = _SlowOrders();
    final outcomes = [
      await CustomerQuoteCommands(quotes).convert('ws-1', 'quote-1', draftRevision: 1, requestId: 'req-1'),
      await CustomerOrderCommands(orders).invoice('ws-1', 'order-1', draftRevision: 1, requestId: 'req-2'),
    ];
    for (final outcome in outcomes) {
      expect(outcome, isA<CommandUnreached<QuoteConverted>>().having((u) => u.nothingDone, 'nothing done', isTrue));
    }
    expect((quotes.reads, orders.reads), (0, 0));
  });

  testWidgets('the month: a customer the server was too slow for reads the sentence and can be issued again', (tester) async {
    final report = MonthIssueReport({
      'anna': (
        attempt: const InvoiceIssueAttempt(workspaceId: 'ws-1', memberId: 'anna', period: '2026-10', requestId: 'req-1'),
        outcome: CommandUnreached<String>(appFailureFrom(_stopped)),
      ),
    });
    await pumpApp(
      tester,
      MonthResultView(
        report: report,
        entries: const [],
        currency: 'EUR',
        busy: false,
        onRetry: () {},
        workspaceId: 'ws-1',
        onFixCustomer: (_) async {},
        onFixBusiness: (_) async {},
      ),
      size: const Size(390, 844),
      overrides: standardTestOverrides(money: money),
    );
    await _frames(tester);
    expect(find.text(_tooSlow), findsOneWidget);
    final retry = find.descendant(of: _key('invoice-month-retry'), matching: find.byType(Text));
    expect(tester.widget<Text>(retry).data, 'Retry for these');
  });
}
