// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server refuses to give a movement recorded for one customer to another and names that customer. The review of the
// movement says so; while the app is being filmed the real name stands nowhere on the page.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Invoice _invoice(String number, int total, {String member = 'm1', String name = 'Demo Member'}) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: member,
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'EUR',
  memberName: name,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// A bank that refuses every split with the detail [details]: the movement is recorded for another customer.
class _RefusingBank extends FakeBankStatementRepository {
  _RefusingBank(this.details, {required super.money, required super.today});

  final String details;

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) => throw PostgrestException(
    message: 'this payment is recorded for another customer: take it back first',
    code: DkCode.dkb04,
    details: details,
  );
}

const _withId = '{"reason": "recorded_for", "member_id": "m-ada", "customer": "Ada Lovelace"}';
const _withoutId = '{"reason": "recorded_for", "customer": "Ada Lovelace"}';

void main() {
  Finder key(String k) => find.byKey(ValueKey(k));

  /// Gives a movement to an invoice of Ben and is refused with [details], [filming] or not.
  Future<void> refused(WidgetTester tester, String details, {required bool filming}) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final invoices = [_invoice('B', 20000, member: 'm-ben', name: 'Ben Bright')];
    final money = DemoMoney()..invoices.addAll(invoices);
    final bank = _RefusingBank(details, money: money, today: DateTime.utc(2026, 10, 26));
    final day = DateTime.utc(2026, 10, 20);
    await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [BankLine(position: 1, bookingDate: day, valueDate: day, amountCents: 15000, currency: 'EUR', transactionId: 'T')],
      ),
      sourceSha256: 'c' * 64,
      fileName: 'm.xml',
    );
    final statement = (await bank.fetchStatements('ws-1')).single;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recordingPrivacyProvider.overrideWithValue(filming),
          bankStatementRepositoryProvider.overrideWithValue(bank),
          invoicesProvider.overrideWith((ref) async => invoices),
          invoiceMatchesProvider.overrideWith((ref) async => {...money.invoiceMatchesStore}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BankLinesView(workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final line = (await bank.fetchLines(statement.id)).single;
    for (final what in ['bank-line-tile-${line.id}', 'bank-match-invoice-id-B', 'bank-match-confirm']) {
      await tester.ensureVisible(key(what));
      await tester.tap(key(what));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the refusal names the customer the movement is recorded for', (tester) async {
    await refused(tester, _withId, filming: false);
    expect(find.textContaining('This payment is recorded for Ada Lovelace. Take it back first.'), findsOneWidget);
  });

  testWidgets('filmed, it says the name the lists give that customer', (tester) async {
    await refused(tester, _withId, filming: true);
    expect(find.textContaining('Ada'), findsNothing);
    expect(find.textContaining('Lovelace'), findsNothing);
    expect(
      find.textContaining('This payment is recorded for ${recordingName('m-ada', 'Ada Lovelace')}. Take it back first.'),
      findsOneWidget,
    );
  });

  testWidgets('filmed, a refusal that does not say who the name belongs to speaks of another customer', (tester) async {
    await refused(tester, _withoutId, filming: true);
    expect(find.textContaining('Ada'), findsNothing);
    expect(find.textContaining('Lovelace'), findsNothing);
    expect(find.textContaining('This payment is recorded for another customer. Take it back first.'), findsOneWidget);
  });
}
