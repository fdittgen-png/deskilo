// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words on top of a statement, on every width and with large text.

import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_check.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_statement_check_note.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A statement of [month] with its two balances.
StoredBankStatement _statement(int month, int? opening, int closing) => StoredBankStatement(
  id: 's$month',
  format: BankFileFormat.camt053,
  account: 'A-1',
  currency: 'EUR',
  from: DateTime.utc(2026, month),
  to: DateTime.utc(2026, month, 28),
  lineCount: 1,
  openCount: 0,
  openingCents: opening,
  closingCents: closing,
);

/// Shows the note of a statement that opens with [opening], after one that closed with 8,148.08, its text [scale] times
/// as large.
Future<void> _pump(WidgetTester tester, {required int? opening, required int closing, double scale = 2}) {
  final line = StoredBankLine(
    id: 'l',
    position: 1,
    bookingDate: DateTime.utc(2026, 2, 2),
    valueDate: DateTime.utc(2026, 2, 2),
    amountCents: 10000,
    currency: 'EUR',
    status: BankLineStatus.matched,
  );
  final check = BankStatementCheck.of(_statement(2, opening, closing), [line], [_statement(1, 0, 814808)]);
  return tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Scaffold(body: BankStatementCheckNote(check: check, currency: 'EUR')),
        ),
      ),
    ),
  );
}

void main() {
  for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (768.0, 2.0), (1440.0, 1.0), (1440.0, 2.0)]) {
    testWidgets('a gap is said with its amount, at ${width.toInt()}, text ${scale.toInt()}x', (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, opening: 309889, closing: 319889, scale: scale);
      expect(find.textContaining('5,049.19 missing between two statements'), findsOneWidget);
      expect(find.textContaining('It adds up'), findsOneWidget);
      expect(find.text('1 of 1 explained'), findsOneWidget);
      expect(tester.getRect(find.byType(BankStatementCheckNote)).right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a statement that follows says so, and a worked out opening balance is named', (tester) async {
    await _pump(tester, opening: null, closing: 824808);
    expect(find.text('Follows the last statement'), findsOneWidget);
    expect(find.text('The opening balance is worked out from the closing balance.'), findsOneWidget);
  });
}
