// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two money questions that open through the modal gate: the standard accounts
// of a SAF-T file, asked twice at once, open once; the question about an
// invoice whose answer was lost is one per attempt, so a second attempt asks
// its own question and never hears the first one's outcome.
import 'dart:async';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/issue_invoice.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_unknown_outcome_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/saft_standard_accounts_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';

/// Pumps an empty page and answers the context a question is asked from.
Future<BuildContext> _page(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Text('page')),
    ),
  );
  await tester.pump();
  return tester.element(find.text('page'));
}

/// Lets a dialog come in or go.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('the standard accounts, asked for twice at once, are confirmed in one dialog', (tester) async {
    final context = await _page(tester);
    Future<Map<String, AccountMapValue>?> ask() => showSafTStandardAccountsDialog(context, const [
      (
        code: '440',
        name: 'Suppliers',
        suggestion: AccountMapValue(format: 'saf_t', role: 'payable', account: '3300', label: 'Payables'),
      ),
    ]);
    final first = ask();
    unawaited(ask());
    await _settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('saft-standard-confirm')));
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect((await first)!['440']!.account, '3300');
  });

  testWidgets('a lost answer is asked about once per attempt', (tester) async {
    final context = await _page(tester);
    final money = DemoMoney();
    final issuance = InvoiceIssuance(money.invoiceCommands, money.invoiceQueries);
    Future<CommandOutcome<String>?> ask(String period) => showInvoiceUnknownOutcomeDialog(
      context,
      issuance: issuance,
      attempt: _attempts[period]!,
      unknown: CommandUnreached<String>(Defect(StateError('lost'))),
    );
    unawaited(ask('2026-08'));
    unawaited(ask('2026-08'));
    unawaited(ask('2026-09'));
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNWidgets(2));
  });
}

/// One attempt per period, each kept so asking again is asking about the same one.
final _attempts = {
  for (final period in ['2026-08', '2026-09'])
    period: InvoiceIssueAttempt(workspaceId: 'ws-1', memberId: 'member-1', period: period),
};
