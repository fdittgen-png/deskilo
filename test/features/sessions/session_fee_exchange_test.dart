// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of a fee statement that says what is owed, around the exchange of the app's bill for the supplier's invoice: what
// linking will do, who may do it, and what the invoice still needs afterwards.
import 'package:deskilo/features/sessions/domain/session_fee_statements.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_document.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A confirmed statement of EUR 100 owed by a document in [state], [generated] by the app or the supplier's invoice.
SessionFeeStatement _statement(String state, {required bool generated}) => SessionFeeStatement.fromJson({
  'id': 'st',
  'supplier_id': 'teacher',
  'supplier_name': 'Teacher',
  'period_start': '2026-10-01',
  'period_end': '2026-11-01',
  'currency': 'EUR',
  'state': 'confirmed',
  'revision': 2,
  'lines': const <Object>[],
  'to_settle': const <Object>[],
  'total_minor': 10000,
  'document': {
    'purchase_id': 'doc',
    'state': state,
    'currency': 'EUR',
    'gross_minor': 10000,
    'reference': generated ? '' : 'RE-7',
    'origin': generated ? 'generated' : 'linked',
  },
});

/// Shows the part of [statement] to a reader who [mayWithdraw] an approved bill.
Future<void> _show(WidgetTester tester, SessionFeeStatement statement, {bool? mayWithdraw, VoidCallback? again}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SessionFeeDocument(
            statement: statement,
            unlinked: 1,
            onLink: () {},
            onOpenBill: (_) {},
            onMakeAgain: again,
            mayWithdraw: mayWithdraw,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  final en = AppLocalizationsEn();
  final right = find.text(en.sessionFeeExchangeRight);

  testWidgets('before the exchange it says that the approved bill goes and the invoice waits', (tester) async {
    await _show(tester, _statement('approved', generated: true), mayWithdraw: true);
    expect(find.text(en.sessionFeeExchangeAhead), findsOneWidget);
    expect(right, findsNothing);
    expect(find.byKey(const ValueKey('fee-link')), findsOneWidget);
  });

  testWidgets('a reader who may not approve expenses is told who can', (tester) async {
    await _show(tester, _statement('approved', generated: true), mayWithdraw: false);
    expect(right, findsOneWidget);
    // a right that is not read yet is not denied
    await _show(tester, _statement('approved', generated: true));
    expect(right, findsNothing);
  });

  testWidgets('a bill that still waits is replaced as before, without a word of a withdrawal', (tester) async {
    await _show(tester, _statement('pending', generated: true), mayWithdraw: false);
    expect(find.text(en.sessionFeeExchangeAhead), findsNothing);
    expect(right, findsNothing);
  });

  testWidgets('after the exchange the invoice waits for its approval', (tester) async {
    await _show(tester, _statement('pending', generated: false));
    expect(find.text(en.sessionFeeExchangeWaits), findsOneWidget);
    expect(find.textContaining('RE-7'), findsOneWidget);
  });

  testWidgets('a rejected invoice leaves both ways: link another or write the bill again', (tester) async {
    await _show(tester, _statement('rejected', generated: false), again: () {});
    expect(find.text(en.sessionFeeExchangeWaits), findsNothing);
    expect(find.byKey(const ValueKey('fee-link')), findsOneWidget);
    expect(find.byKey(const ValueKey('fee-bill-again')), findsOneWidget);
  });
}
