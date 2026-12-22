// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The withdrawal notices a business received: an open one names the person, what was received and what is open, with the
// actions that apply there. What can issue a credit note is offered only to who issues invoices as well; the others read
// who decides it. Declining asks what to tell the person. A failed read says so.
import 'package:deskilo/features/money/presentation/invoicing/withdrawal_notices_card.dart';
import 'package:deskilo/features/money/providers/withdrawal_providers.dart';
import 'package:deskilo/features/workspace/providers/member_display_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WithdrawalNotice _notice(String id, WithdrawalState state, {String invoice = 'i-1', WithdrawalReason reason = WithdrawalReason.none}) => WithdrawalNotice(
  id: id, invoiceId: invoice, pass: 'Cinq cours', number: 'F-7', memberName: 'Clara Dubois',
  receivedAt: DateTime.utc(2026, 12, 15, 9), state: state, reason: reason, currency: 'EUR');

class _Port implements WithdrawalPort {
  _Port(this.rows, {this.fails = false});

  final List<WithdrawalNotice> rows;
  final bool fails;
  final List<(String, WithdrawalAction, String)> settled = [];

  @override
  Future<List<WithdrawalNotice>> notices(String workspace) async => fails ? throw StateError('unreadable') : rows;

  @override
  Future<void> settle(String workspace, {required String notice, required WithdrawalAction action, String note = ''}) async =>
      settled.add((notice, action, note));

  @override
  Future<List<BoughtPass>> passes(String? workspace) async => const [];

  @override
  Future<WithdrawalNotice> send(String workspace,
          {required String requestId, required String purchase, String statement = ''}) =>
      throw UnimplementedError();
}

Future<void> _pump(WidgetTester tester, _Port port,
    {bool bills = true, bool issues = true, bool reads = true, String? invoice}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      withdrawalPortProvider.overrideWith((ref, workspace) => port),
      mayManageBillingProvider.overrideWithValue(bills),
      mayIssueInvoicesProvider.overrideWithValue(issues),
      mayViewFinancesProvider.overrideWithValue(reads),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: WithdrawalNoticesCard(workspaceId: 'ws-1', invoiceId: invoice))),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('who manages the billing and issues invoices accepts a notice', (tester) async {
    final port = _Port([_notice('n-1', WithdrawalState.toDecide)]);
    await _pump(tester, port);
    expect(find.text('Clara Dubois'), findsOneWidget);
    expect(find.textContaining('invoice F-7'), findsOneWidget);
    expect(_key('withdrawal-needs-issuer-n-1'), findsNothing);
    await tester.tap(_key('withdrawal-accept-n-1'));
    await tester.pumpAndSettle();
    expect(port.settled.single, ('n-1', WithdrawalAction.accept, ''));
  });

  testWidgets('who issues no invoices may decline, and reads who accepts', (tester) async {
    final port = _Port([_notice('n-1', WithdrawalState.toDecide), _notice('n-2', WithdrawalState.creditOpen, reason: WithdrawalReason.failed)]);
    await _pump(tester, port, issues: false);
    expect(_key('withdrawal-accept-n-1'), findsNothing);
    expect(_key('withdrawal-retry-n-2'), findsNothing);
    expect(_key('withdrawal-byHand-n-2'), findsOneWidget);
    expect(_key('withdrawal-needs-issuer-n-1'), findsOneWidget);
    await tester.tap(_key('withdrawal-decline-n-1'));
    await tester.pumpAndSettle();
    expect(find.byType(WithdrawalNoteDialog), findsOneWidget);
    expect(tester.widget<FilledButton>(_key('withdrawal-note-ok')).onPressed, isNull, reason: 'a refusal says why');
    await tester.enterText(find.byType(TextField), 'The course was over');
    await tester.pump();
    await tester.tap(_key('withdrawal-note-ok'));
    await tester.pumpAndSettle();
    expect(port.settled.single, ('n-1', WithdrawalAction.decline, 'The course was over'));
  });

  testWidgets('a settled notice shows on its invoice only, and nobody without the invoices reads any', (tester) async {
    final port = _Port([_notice('n-1', WithdrawalState.settled), _notice('n-2', WithdrawalState.settled, invoice: 'i-2')]);
    await _pump(tester, port);
    expect(_key('withdrawals'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, port, invoice: 'i-1');
    expect(_key('withdrawal-n-1'), findsOneWidget);
    expect(_key('withdrawal-n-2'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, port, issues: false, reads: false, invoice: 'i-1');
    expect(_key('withdrawals'), findsNothing);
  });

  testWidgets('a failed read says so', (tester) async {
    await _pump(tester, _Port(const [], fails: true));
    expect(_key('withdrawals-failed'), findsOneWidget);
  });
}
