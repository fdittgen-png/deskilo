// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a bank says about a movement while the app is being filmed: the statement, every decision on a line, the preview
// of an import and the bank lines of a purchase hold invented people only, one per other party, and the suggestions are
// those of the real words.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart' show BankFileFormat;
import 'package:deskilo/features/money/presentation/widgets/bank_csv_mapping_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_statements_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_bank_lines.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything the movements below say about a real person or company, in one part per text.
const _real = [
  'Marchand', 'Garance', 'Papeterie', 'Verdier', 'Perrault', 'Loyer', 'E2E-778', 'TX-991', 'FR7630006000011234567890189',
  'VIR-55', 'Note privee', //
];

const _name = 'Colette Marchand';
const _iban = 'FR7630006000011234567890189';

/// A movement as the server sends it, with every text the bank wrote and [more] of its facts.
StoredBankLine _line(String id, int position, int cents, [Map<String, Object?> more = const {}]) => StoredBankLine.fromJson({
  'id': id,
  'position': position,
  'booking_date': '2026-10-20',
  'value_date': '2026-10-21',
  'amount_cents': cents,
  'currency': 'EUR',
  'status': 'open',
  'counterparty_name': _name,
  'counterparty_iban': _iban,
  'remittance': 'Loyer octobre Marchand F-2026-0042',
  'end_to_end_id': 'E2E-778',
  'transaction_id': 'TX-991',
  'reference': 'VIR-55',
  ...more,
})!;

/// The other side of a movement on another line.
Map<String, Object?> _pair(String id, int cents) => {
  'id': id, 'statement_id': 's2', 'value_date': '2026-10-19', 'amount_cents': cents, 'counterparty_name': 'Hugo Perrault',
};

final _lines = [
  _line('l1', 1, 25000, {'reference': ''}),
  _line('l2', 2, 9900, {'remittance': 'Loyer', 'end_to_end_id': '', 'transaction_id': '', 'counterparty_name': _name.toUpperCase()}),
  _line('l3', 3, 1200, {'counterparty_name': '', 'counterparty_iban': '', 'remittance': '', 'reference': ''}),
  _line('l4', 4, -30000, {'pair_candidates': [_pair('p1', 30000)]}),
  _line('l5', 5, 30000, {'return_candidates': [_pair('p2', -30000)]}),
  _line('l6', 6, -7900, {
    'counterparty_name': 'Papeterie Verdier',
    'outgoing_candidates': [
      {'id': 'o1', 'amount_cents': 7900, 'paid_on': '2026-10-19', 'reference': 'VIR-55', 'payee': 'Papeterie Verdier'},
    ],
    'bill_candidates': [
      {
        'id': 'b1', 'obligation_id': 'b1', 'revision': 1, 'supplier': 'Papeterie Verdier', 'reference': 'R-1', 'due_on': '2026-10-25',
        'amount_cents': 7900, 'remaining_cents': 7900, 'iban_matches': true, //
      },
    ],
  }),
  _line('l7', 7, -100, {'status': 'set_aside', 'set_aside': {'kind': 'other', 'note': 'Note privee'}}),
  _line('l8', 8, 5000, {'status': 'recorded', 'payment_member_id': 'm-9', 'payment_member_name': 'Philippe Garance'}),
];

/// The server with those movements; a purchase was recorded from one of them.
class _Bank implements BankStatementRepository {
  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => _lines;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An open invoice of [customer], whose number the first movement holds.
Invoice _invoiceOf(String customer) => Invoice(
  id: 'inv-42',
  workspaceId: 'ws-1',
  memberId: 'm-42',
  number: 'F-2026-0042',
  issuedAt: DateTime.utc(2026, 3, 31),
  title: 'F-2026-0042',
  lines: const <InvoiceLine>[],
  totalCents: 25000,
  currency: 'EUR',
  memberName: customer,
  memberAddress: '',
  workspaceName: 'Demo',
  workspaceAddress: '',
  issuerName: 'Demo',
  signature: '',
);

/// Every text on the screen: written, typed into a field, in a tooltip or said by a screen reader.
Iterable<String> _shown(WidgetTester tester) sync* {
  for (final w in tester.allWidgets) {
    if (w is RichText) yield w.text.toPlainText();
    if (w is EditableText) yield w.controller.text;
    if (w is Tooltip) yield w.message ?? '';
    if (w is Semantics) yield '${w.properties.label ?? ''} ${w.properties.value ?? ''} ${w.properties.hint ?? ''}';
  }
}

/// Fails for each real word on the screen.
void _expectNothingReal(WidgetTester tester, String where) {
  final texts = _shown(tester).toList();
  for (final word in _real) {
    expect(
      texts.where((t) => t.toLowerCase().contains(word.toLowerCase())),
      isEmpty,
      reason: '$where shows "$word"',
    );
  }
}

/// The overrides of a page of the bank, with recording on or off.
ProviderContainer _container({required bool recording}) => ProviderContainer(
  overrides: [
    recordingPrivacyProvider.overrideWithValue(recording),
    bankStatementRepositoryProvider.overrideWithValue(_Bank()),
    invoicesProvider.overrideWith((ref) async => [_invoiceOf(_name)]),
    invoiceMatchesProvider.overrideWith((ref) async => const {}),
    workspaceMembersProvider.overrideWith((ref) async => const []),
    memberNamesProvider.overrideWith((ref) async => const {}),
  ],
);

void main() {
  /// Shows [body] in a tall window.
  Future<void> show(WidgetTester tester, ProviderContainer container, Widget body) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: body),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The page of the statement.
  Future<void> statement(WidgetTester tester, {required bool recording}) => show(
    tester,
    _container(recording: recording),
    BankLinesView(
      workspaceId: 'ws-1',
      statement: StoredBankStatement(
        id: 's1',
        format: BankFileFormat.camt053,
        account: 'CH9300762011623852957',
        currency: 'EUR',
        from: DateTime.utc(2026, 10),
        to: DateTime.utc(2026, 10, 31),
        lineCount: _lines.length,
        openCount: 6,
      ),
      canMatch: true,
      canReconcile: true,
    ),
  );

  testWidgets('recording: the movements of a statement hold no word the bank wrote', (tester) async {
    await statement(tester, recording: true);
    for (final l in _lines) {
      expect(find.byKey(ValueKey('bank-line-tile-${l.id}')), findsOneWidget);
    }
    _expectNothingReal(tester, 'the statement');
  });

  for (final l in _lines) {
    testWidgets('recording: the decision on the movement ${l.id} holds no word the bank wrote', (tester) async {
      await statement(tester, recording: true);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${l.id}')));
      await tester.pumpAndSettle();
      _expectNothingReal(tester, 'the decision on ${l.id}');
      // the first dialog of a transfer and of a return offers a way on: what comes behind it is covered as well
      for (final key in ['bank-pair-else', 'bank-not-invoice', 'bank-match-as-return', 'bank-return-else', 'bank-out-record-bill']) {
        final on = find.byKey(ValueKey(key));
        if (on.evaluate().isEmpty) continue;
        await tester.tap(on);
        await tester.pumpAndSettle();
        _expectNothingReal(tester, 'behind $key of ${l.id}');
      }
    });
  }

  for (final (id, key) in [('l4', 'bank-pair-p1'), ('l5', 'bank-return-p2'), ('l6', 'bank-out-o1'), ('l6', 'bank-out-bill-b1')]) {
    testWidgets('not recording: the choice $key is offered with the name the server wrote', (tester) async {
      final real = id == 'l6' ? 'Papeterie Verdier' : 'Hugo Perrault';
      await statement(tester, recording: false);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-$id')));
      await tester.pumpAndSettle();
      if (id == 'l5') {
        // its text names an open invoice, which comes first: the return stands among the other ends
        expect(find.byKey(ValueKey(key)), findsNothing);
        for (final way in ['bank-not-invoice', 'bank-match-as-return']) {
          await tester.ensureVisible(find.byKey(ValueKey(way)));
          await tester.tap(find.byKey(ValueKey(way)));
          await tester.pumpAndSettle();
        }
      }
      expect(find.descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining(real)), findsOneWidget);
    });
  }

  testWidgets('not recording: the movements read as the bank wrote them', (tester) async {
    await statement(tester, recording: false);
    final texts = _shown(tester).join('\n');
    for (final word in ['Colette Marchand', 'Loyer octobre Marchand F-2026-0042', 'Papeterie Verdier', 'Philippe Garance']) {
      expect(texts, contains(word));
    }
  });

  test('one other party is one invented person; a movement of a member has the name of the lists', () async {
    final container = _container(recording: true);
    addTearDown(container.dispose);
    final work = await container.read(bankWorkListProvider('s1').future);
    final shown = {for (final i in work.items) i.line.id: i.line};
    expect(shown['l1']!.counterpartyName, isNot(contains('Marchand')));
    expect(shown['l2']!.counterpartyName, shown['l1']!.counterpartyName, reason: 'the same account');
    expect(shown['l8']!.counterpartyName, recordingName('m-9', _name));
    expect(shown['l8']!.paymentMemberName, recordingName('m-9', 'Philippe Garance'));
    final empty = shown['l3']!;
    expect((empty.counterpartyName, empty.counterpartyIban, empty.remittance, empty.reference), ('', '', '', ''));
    expect((shown['l1']!.amountCents, shown['l1']!.valueDate), (25000, DateTime.utc(2026, 10, 21)));
  });

  test('the suggestions are the same with recording on and off', () async {
    /// What is suggested for each movement, without the words it is shown with.
    Future<List<String>> suggested({required bool recording}) async {
      final container = _container(recording: recording);
      addTearDown(container.dispose);
      final work = await container.read(bankWorkListProvider('s1').future);
      return [
        for (final i in work.items)
          '${i.line.id} ${i.line.status.name} ${[for (final s in i.suggestions) '${s.invoice.id} ${s.basis}']} '
              '${i.sureMatch?.invoice.id} ${i.sureMatch?.basis}',
      ];
    }

    final real = await suggested(recording: false);
    expect(await suggested(recording: true), real);
    expect(real.first, contains('inv-42'), reason: 'there is a suggestion to compare');
  });

  test('recording: a bill recorded from a movement starts without any text; the open bill it fits is still found', () async {
    BankWorkItem bought(BankWorkList work) => work.items.firstWhere((i) => i.line.id == 'l6');
    final filmed = _container(recording: true);
    final plain = _container(recording: false);
    addTearDown(filmed.dispose);
    addTearDown(plain.dispose);
    final shown = bought(await filmed.read(bankWorkListProvider('s1').future));
    final real = bought(await plain.read(bankWorkListProvider('s1').future));
    expect(real.billProposal, isNotNull);
    expect(shown.billProposal, isNotNull);
    expect(shown.suggestedBill?.bill.obligationId, real.suggestedBill?.bill.obligationId);
    expect(real.suggestedBill?.bill.obligationId, 'b1');
    expect(shown.suggestedBill?.basis, real.suggestedBill?.basis);
    expect(shown.suggestedBill?.bill.supplier, shown.line.counterpartyName);
    expect(shown.line.outgoingCandidates.single.payee, shown.line.counterpartyName, reason: 'one name for one party');
  });

  test('recording: the first row of a spreadsheet is shown when it holds headings, not when it is a movement', () {
    expect(holdsBankMovement(['Date', 'Libelle', 'Montant']), isFalse);
    expect(holdsBankMovement(['20/10/2026', 'Colette Marchand', '250,00']), isTrue);
  });

  /// What the choices of the date column read in the mapping sheet of the spreadsheet [csv].
  Future<List<String>> columnChoices(WidgetTester tester, String csv, {required bool filming}) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBankCsvMapping(
                context,
                utf8.encode(csv),
                account: const BankAccount(id: 'a1', name: 'Compte courant', currency: 'EUR'),
                filming: filming,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final field = tester.widget<AppDropdownField<int?>>(find.byKey(const ValueKey('bank-csv-date')));
    return [for (final (_, text) in field.items) text];
  }

  const movements = '20/10/2026;Colette Marchand;250,00\n21/10/2026;Papeterie Verdier;-79,00\n';

  testWidgets('recording: the columns of a spreadsheet without headings are told by their number', (tester) async {
    final choices = await columnChoices(tester, movements, filming: true);
    expect(choices, hasLength(3));
    expect(choices.toSet(), hasLength(3), reason: 'each column can be told from the next');
    expect(choices.join(), isNot(contains('Marchand')));
    expect(choices.join(), isNot(contains('250')));
    _expectNothingReal(tester, 'the mapping sheet');
  });

  testWidgets('not recording: the columns of a spreadsheet hold what its first row says', (tester) async {
    final choices = await columnChoices(tester, movements, filming: false);
    expect(choices.join(), contains('Marchand'));
  });

  testWidgets('a column whose heading is empty is told by its number', (tester) async {
    final choices = await columnChoices(tester, 'Date;;Montant\n20/10/2026;x;250,00\n', filming: false);
    expect(choices.first, 'Date');
    expect(choices[1].trim(), contains('2'));
  });

  test('recording: the bank lines of a purchase name an invented party', () {
    final shown = recordingPurchaseBankLines(
      PurchaseBankLines(
        from: PurchaseBankLine(
          id: 'l6',
          statementId: 's1',
          bookingDate: DateTime.utc(2026, 10, 20),
          amountCents: -7900,
          currency: 'EUR',
          counterpartyName: 'Papeterie Verdier',
          reference: 'VIR-55',
        ),
      ),
    ).from!;
    expect(shown.counterpartyName, allOf(isNotEmpty, isNot(contains('Verdier'))));
    expect(shown.reference, allOf(isNotEmpty, isNot(contains('VIR'))), reason: 'the reference is replaced whole');
    expect((shown.id, shown.amountCents), ('l6', -7900));
  });

  testWidgets('recording: the preview of an import holds no word of the file; what is stored is the file', (tester) async {
    final money = DemoMoney();
    final bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 5, 2));
    final ofx = File('test/features/money/fixtures/bank/ofx_french_1252.ofx').readAsBytesSync();
    const account = BankAccount(id: 'a', name: 'Compte courant', iban: 'FR7699999000011234567890152', currency: 'EUR');
    final container = ProviderContainer(
      overrides: [
        recordingPrivacyProvider.overrideWithValue(true),
        filePickerProvider.overrideWithValue((_) async => XFile.fromData(Uint8List.fromList(ofx), name: 'releve.ofx')),
        bankStatementRepositoryProvider.overrideWithValue(bank),
        bankAccountRepositoryProvider.overrideWithValue(FakeBankAccountRepository(bank, accounts: [account])),
        invoicesProvider.overrideWith((ref) async => [_invoiceOf('Atelier Lumi')]),
        invoiceMatchesProvider.overrideWith((ref) async => const {}),
      ],
    );
    await show(
      tester,
      container,
      const BankStatementsView(workspaceId: 'ws-1', currency: 'EUR', canMatch: true, canReconcile: true),
    );
    await tester.tap(find.byKey(const ValueKey('bank-import')));
    await tester.pumpAndSettle();
    expect(find.text('Import 9 movements'), findsOneWidget);
    final texts = _shown(tester).join('\n');
    expect(texts, isNot(contains('MARIE')));
    expect(texts, isNot(contains('LOYER')));
    expect(texts.toLowerCase(), isNot(contains('lumi')));
    expect(texts, contains('F-2026-0042'), reason: 'the proposal is that of the real words');
    _expectNothingReal(tester, 'the preview');

    await tester.tap(find.byKey(const ValueKey('bank-preview-import')));
    await tester.pumpAndSettle();
    final stored = await bank.fetchLines((await bank.fetchStatements('ws-1')).single.id);
    expect(stored.map((l) => '${l.counterpartyName} ${l.remittance}').join(), contains('MARIE'));
  });
}
