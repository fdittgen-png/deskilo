// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people a bank movement names, on the page and in its decision: invented ones while recording, also when no list of
// names has been read.
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart' show BankFileFormat;
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _paid = 'Rosalind Vasseur';
const _declared = 'Bertrand Quillon';
const _offered = 'Colette Marchand';
const _refunded = 'Philippe Garance';

/// A movement of 250.00 as the server sends it, with [more] of its facts.
StoredBankLine _line(String id, int position, String status, Map<String, Object?> more) => StoredBankLine.fromJson({
  'id': id, 'position': position, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
  'amount_cents': 25000, 'currency': 'EUR', 'status': status, ...more,
})!;

/// A declared payment of [payer].
Map<String, Object?> _payment(String id, String payer) => {
  'id': id, 'member_id': 'member-of-$id', 'payer': payer, 'amount_cents': 25000, 'invoice_numbers': ['2026-001'],
};

/// The server's lines: a customer's payment, one attached to a declared payment, and one a declared payment is offered for,
/// and money out a refund is offered for.
class _Bank implements BankStatementRepository {
  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [
    _line('l1', 1, 'recorded', {'payment_member_id': 'member-7', 'payment_member_name': _paid}),
    _line('l2', 2, 'matched', {'declared_payment': _payment('p1', _declared)}),
    _line('l3', 3, 'open', {'declared_candidates': [_payment('p2', _offered)]}),
    _line('l4', 4, 'open', {
      'amount_cents': -7900,
      'refund_candidates': [{'id': 'cn-1', 'number': 'CN-1', 'customer': _refunded, 'amount_cents': 7900}],
    }),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  /// The page of the statement with an empty list of names.
  Future<void> pump(WidgetTester tester, {required bool recording}) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recordingPrivacyProvider.overrideWithValue(recording),
          bankStatementRepositoryProvider.overrideWithValue(_Bank()),
          invoicesProvider.overrideWith((ref) async => const []),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
          workspaceMembersProvider.overrideWith((ref) async => const []),
          memberNamesProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BankLinesView(
              workspaceId: 'ws-1',
              statement: StoredBankStatement(
                id: 's1',
                format: BankFileFormat.camt053,
                account: 'FR7612345',
                currency: 'EUR',
                from: DateTime.utc(2026, 10),
                to: DateTime.utc(2026, 10, 31),
                lineCount: 4,
                openCount: 2,
              ),
              canMatch: true,
              canReconcile: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the decision of the line [id].
  Future<void> decide(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(ValueKey('bank-line-tile-$id')));
    await tester.pumpAndSettle();
  }

  testWidgets('recording: neither the lines nor their decisions hold a real name', (tester) async {
    await pump(tester, recording: true);
    void hidden() {
      for (final real in [_paid, _declared, _offered, _refunded]) {
        expect(find.textContaining(real), findsNothing, reason: real);
      }
    }

    hidden();
    expect(find.textContaining(recordingName('member-7', _paid)), findsWidgets, reason: 'the name the lists give this member');
    expect(find.textContaining(recordingName('member-of-p1', _declared)), findsWidgets);
    await decide(tester, 'l1');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(recordingName('member-7', _paid))), findsWidgets);
    hidden();
  });

  for (final (id, real) in [('l2', _declared), ('l3', _offered), ('l4', _refunded)]) {
    testWidgets('recording: the decision on the line $id holds no real name', (tester) async {
      await pump(tester, recording: true);
      await decide(tester, id);
      expect(find.textContaining(real), findsNothing);
    });
  }

  testWidgets('not recording: the names the server wrote stand', (tester) async {
    await pump(tester, recording: false);
    expect(find.textContaining(_paid), findsWidgets);
    expect(find.textContaining(_declared), findsWidgets);
    await decide(tester, 'l1');
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(_paid)), findsWidgets);
  });

  testWidgets('not recording: the refund offered for money out names its customer', (tester) async {
    await pump(tester, recording: false);
    await decide(tester, 'l4');
    expect(find.textContaining(_refunded), findsWidgets);
  });

  test('a recording leaves an empty name empty, and every other fact of the line as it was', () async {
    final container = ProviderContainer(overrides: [
      recordingPrivacyProvider.overrideWithValue(true),
      bankStatementRepositoryProvider.overrideWithValue(_Bank()),
      invoicesProvider.overrideWith((ref) async => const []),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
    ]);
    addTearDown(container.dispose);
    final work = await container.read(bankWorkListProvider('s1').future);
    final lines = [for (final i in work.items) i.line];
    expect(lines[2].paymentMemberName, isEmpty);
    expect(lines[2].declaredCandidates.single.payer, recordingName('member-of-p2', _offered));
    expect(lines[1].declaredPayment!.invoiceNumbers, ['2026-001']);
    expect(lines[1].amountCents, 25000);
    final refund = lines.last.refundCandidates.single;
    expect(refund.customer, recordingName('cn-1', _refunded));
    expect((refund.number, refund.amountCents), ('CN-1', 7900));
  });
}
