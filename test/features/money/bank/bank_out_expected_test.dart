// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 PR 1 -- what a contract of the business expects is proposed on the debit. The server's rule (pgTAP 866):
// for an open debit that carries nothing, the occurrences of a supplier the line names, due within the matching
// window and matched to no bill, the debit's amount alone first, then summed with another of the same supplier,
// then the others with their difference. Here: the line reads them, the Demo proposes them by the same rule (an
// occurrence already matched is not proposed), and a debit of 1,000.00 to the lessor's IBAN lists the rent of
// January under the bills with its reason; chosen, the bill dialog opens with the lessor, 1,000.00 and "Rent of
// January", and once saved the bill is sent to approval and its line matched to the rent. A rent of 1,000.00 and an
// advance of 150.00 in one debit are both matched to the bill's one line.
import 'package:deskilo/core/demo/data/bank_accounts_and_returns.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/format/cents.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/application/commitment_commands.dart';
import 'package:deskilo/features/money/application/expected_bill_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../purchase_bill_form_kit.dart';

const _lessor = 'sup-lessor';
const _iban = 'FR1420041010050500013M02606';

ExpectedOccurrence _occ(String id, int cents, {int month = 1, LeaseTermKind kind = LeaseTermKind.rent}) =>
    ExpectedOccurrence(
      id: id,
      dueOn: DateTime.utc(2026, month),
      amountCents: cents,
      supplierId: _lessor,
      supplier: 'SCI Les Tilleuls',
      termKind: kind,
      namedBy: ExpectedNamedBy.iban,
      fit: ExpectedFit.exact,
    );

CommitmentOccurrence _commitment(String id, int cents, String term, {int matched = 0}) => CommitmentOccurrence(
  id: id,
  dueOn: DateTime(2026),
  expectedCents: cents,
  matchedCents: matched,
  termId: term,
);

void main() {
  group('the line reads what a contract expects', () {
    Map<String, Object?> row(List<Object?> expected) => {
      'id': 'l1', 'position': 1, 'booking_date': '2026-01-03', 'value_date': '2026-01-03',
      'amount_cents': -115000, 'currency': 'EUR', 'status': 'open', 'expected_candidates': expected,
    };

    test('the sum with its partner, then one that differs, each with how its supplier is named', () {
      final line = StoredBankLine.fromJson(row([
        {
          'occurrence_id': 'rent-1', 'due_on': '2026-01-01', 'amount_cents': 100000, 'supplier_id': _lessor,
          'supplier': 'SCI Les Tilleuls', 'term_kind': 'rent', 'label': 'Rent', 'named_by': 'iban', 'fit': 'sum',
          'difference_cents': 15000,
          'partner': {'occurrence_id': 'adv-1', 'due_on': '2026-01-01', 'amount_cents': 15000,
                      'term_kind': 'service_charge_advance', 'label': 'Service charges'},
        },
        {
          'occurrence_id': 'tel-1', 'due_on': '2026-01-01', 'amount_cents': 3500, 'supplier_id': 'sup-tel',
          'supplier': 'Opale Télécom', 'term_kind': null, 'label': 'Telephone', 'named_by': 'name',
          'fit': 'differs', 'difference_cents': 111500,
        },
      ]))!;
      final [rent, tel] = line.expectedCandidates;
      expect((rent.fit, rent.namedBy, rent.termKind), (ExpectedFit.sum, ExpectedNamedBy.iban, LeaseTermKind.rent));
      expect(rent.together.map((o) => o.id), ['rent-1', 'adv-1']);
      expect(rent.partner!.supplierId, _lessor, reason: 'a partner is of the same supplier');
      expect(rent.partner!.termKind, LeaseTermKind.serviceChargeAdvance);
      expect((tel.fit, tel.namedBy, tel.termKind, tel.label, tel.differenceCents),
          (ExpectedFit.differs, ExpectedNamedBy.name, null, 'Telephone', 111500));
    });

    test('a server before 1227 proposes nothing', () {
      final line = StoredBankLine.fromJson(row([])..remove('expected_candidates'))!;
      expect(line.expectedCandidates, isEmpty);
    });

    test('one bill line is matched to the rent and the advance as far as it goes', () {
      final both = _occ('rent-1', 100000).withPartner(_occ('adv-1', 15000, kind: LeaseTermKind.serviceChargeAdvance));
      List<(String, int)> plan(List<ExpectedOccurrence> o, int gross) => [
        for (final a in expectedAllocations(o, lineNo: 1, lineGrossCents: gross)) (a.occurrenceId, a.cents),
      ];
      expect(plan(both.together, 115000), [('rent-1', 100000), ('adv-1', 15000)]);
      expect(plan([_occ('rent-1', 100000)], 105000), [('rent-1', 100000)], reason: 'the 50.00 more stays on the line');
      expect(plan([_occ('rent-1', 100000)], 95000), [('rent-1', 95000)]);
      expect(plan(both.together, 90000), [('rent-1', 90000)], reason: 'nothing once the line is spent');
    });
  });

  group('the Demo proposes by the server\'s rule', () {
    StoredBankLine debit(int cents, {String iban = _iban, String name = '', int day = 3}) => StoredBankLine(
      id: 'l',
      position: 1,
      bookingDate: DateTime.utc(2026, 1, day),
      valueDate: DateTime.utc(2026, 1, day),
      amountCents: -cents,
      currency: 'EUR',
      status: BankLineStatus.open,
      counterpartyIban: iban,
      counterpartyName: name,
    );
    final open = <DemoExpected>[
      (occurrence: _occ('rent-1', 100000), iban: _iban),
      (occurrence: _occ('rent-2', 100000, month: 2), iban: _iban),
      (occurrence: _occ('adv-1', 15000, kind: LeaseTermKind.serviceChargeAdvance), iban: _iban),
    ];
    List<String> say(List<ExpectedOccurrence> l) => [for (final e in l) '${e.id}/${e.fit.name}/${e.namedBy.name}'];

    test('1,000.00 to the lessor\'s IBAN: the rents first, the advance last with its difference', () {
      final out = demoExpectedFor(debit(100000), open, windowDays: 60);
      expect(say(out), ['rent-1/exact/iban', 'rent-2/exact/iban', 'adv-1/differs/iban']);
      expect(out.last.differenceCents, 85000);
    });

    test('1,150.00: the rent of January summed with the advance; by name when no IBAN is on file', () {
      final byName = [for (final e in open) (occurrence: e.occurrence, iban: '')];
      final out = demoExpectedFor(debit(115000, iban: '', name: 'sci les tilleuls'), byName, windowDays: 60);
      expect(say(out).first, 'rent-1/sum/name');
      expect(out.first.partner?.id, 'adv-1');
    });

    test('nothing outside the window, nor for a counterparty no supplier is', () {
      expect(demoExpectedFor(debit(100000), open, windowDays: 2), hasLength(2), reason: 'January only');
      expect(demoExpectedFor(debit(100000, iban: 'DE89370400440532013000', name: 'Someone'), open, windowDays: 60),
          isEmpty);
    });

    test('an occurrence already matched is not proposed', () {
      final leases = FakePremisesLeaseRepository([
        PremisesLease(
          id: 'lease', revision: 1, supplierId: _lessor, supplierName: 'SCI Les Tilleuls', premises: '1 rue',
          startsOn: DateTime(2026), status: LeaseStatus.active,
          terms: [LeaseTerm(id: 'term-rent', kind: LeaseTermKind.rent, amountCents: 100000, effectiveFrom: DateTime(2026))],
        ),
      ]);
      final commitments = FakeLeaseCommitmentRepository({
        'lease': [_commitment('rent-0', 100000, 'term-rent', matched: 100000), _commitment('rent-1', 100000, 'term-rent')],
      });
      expect([for (final e in demoLeaseExpected(leases, commitments)) e.occurrence.id], ['rent-1']);
    });
  });

  group('on the work list', () {
    late FakeBankStatementRepository bank;
    late FakePurchaseRepository purchases;
    late FakeLeaseCommitmentRepository commitments;

    setUp(() async {
      purchases = FakePurchaseRepository(workspaceId: 'ws-1');
      commitments = FakeLeaseCommitmentRepository({
        'lease': [_commitment('rent-1', 100000, 'term-rent'), _commitment('adv-1', 15000, 'term-adv')],
      });
      bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 1, 5))
        ..openExpected = () => [
          for (final o in commitments.occurrencesByLease['lease']!)
            if (o.matchedCents == 0)
              (
                occurrence: _occ(o.id, o.expectedCents,
                    kind: o.id == 'rent-1' ? LeaseTermKind.rent : LeaseTermKind.serviceChargeAdvance),
                iban: _iban,
              ),
        ];
      await bank.importStatement(
        'ws-1',
        statement: BankStatement(
          format: BankFileFormat.camt054,
          account: 'FR7630006000011234567890189',
          currency: 'EUR',
          lines: [
            for (final (n, cents) in [(1, -100000), (2, -115000)])
              BankLine(
                position: n,
                bookingDate: DateTime.utc(2026, 1, 3),
                valueDate: DateTime.utc(2026, 1, 3),
                amountCents: cents,
                currency: 'EUR',
                transactionId: 'T$n',
                counterpartyName: 'LES TILLEULS GESTION',
                counterpartyIban: _iban,
                remittance: 'Loyer',
              ),
          ],
        ),
        sourceSha256: 'e' * 64,
        fileName: 'rent.xml',
      );
    });

    Future<StoredBankLine> lineAt(int position) async =>
        (await bank.fetchLines((await bank.fetchStatements('ws-1')).single.id))
            .firstWhere((l) => l.position == position);

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final statement = (await bank.fetchStatements('ws-1')).single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            // The page names the year of a period when it is not the current one: today is a day of the statement's month.
            clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 1, 5))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 1, 5))),
            vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true)]),
            bankStatementRepositoryProvider.overrideWithValue(bank),
            purchaseRepositoryProvider.overrideWithValue(purchases),
            leaseCommitmentRepositoryProvider.overrideWithValue(commitments),
            suppliersProvider.overrideWith(
              (ref, ws) async => const [Supplier(id: _lessor, number: '1', name: 'SCI Les Tilleuls')],
            ),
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
                statement: statement,
                canMatch: true,
                canReconcile: true,
                canRecordBill: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    String fieldText(WidgetTester tester, String key) => tester
        .widget<EditableText>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)))
        .controller
        .text;

    testWidgets('a debit of 1,000.00 from the lessor\'s IBAN proposes the rent of the month and opens the bill dialog '
        'with 1,000.00; the saved bill is sent to approval and matched to the rent', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(1)).id}')));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('bank-out-expected-rent-1'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining('Rent of January')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining("Paid to SCI Les Tilleuls's IBAN")), findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining("the debit's amount")), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-out-confirm')));
      await tester.pumpAndSettle();

      expect(fieldText(tester, 'purchase-gross'), centsToMajor(100000));
      await tester.ensureVisible(find.byKey(const ValueKey('purchase-line-more')));
      await tester.tap(find.byKey(const ValueKey('purchase-line-more')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'purchase-description'), 'Rent of January');
      expect(find.byKey(const ValueKey('purchase-supplier-of-$_lessor')), findsOneWidget, reason: 'the lessor chosen');
      await tester.ensureVisible(find.byKey(const ValueKey('purchase-bill-same-date')));
      await tester.tap(find.byKey(const ValueKey('purchase-bill-same-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('purchase-save')));
      await tester.pumpAndSettle();

      final bill = (await purchases.fetchPurchases('ws-1')).single;
      expect(bill.state, PurchaseState.pending, reason: 'sent to approval');
      final rent = commitments.occurrencesByLease['lease']!.firstWhere((o) => o.id == 'rent-1');
      expect(rent.matchedCents, 100000);
      expect(rent.matches.single.purchaseId, bill.id);
      for (final n in [1, 2]) {
        expect([for (final e in (await lineAt(n)).expectedCandidates) e.id], ['adv-1'],
            reason: 'the rent matched is not proposed again');
      }
    });

    test('a rent of 1,000.00 and an advance of 150.00 in one debit: both matched to the bill\'s one line', () async {
      final both = (await lineAt(2)).expectedCandidates.first;
      expect(both.together.map((o) => o.id), ['rent-1', 'adv-1']);
      final id = await purchases.saveDraft(
        'ws-1',
        'req-1',
        oneLineBill(grossCents: 115000, supplierId: _lessor, description: 'Rent of January', originalDate: DateTime(2027, 1, 2)),
      );
      final match = ExpectedBillMatch(purchases, CommitmentCommands(commitments), both.together);
      expect(await match('ws-1', id), isTrue);
      final byId = {for (final o in commitments.occurrencesByLease['lease']!) o.id: o};
      expect((byId['rent-1']!.matchedCents, byId['adv-1']!.matchedCents), (100000, 15000));
      expect({for (final o in byId.values) o.matches.single.lineNo}, {1}, reason: 'the bill\'s one line');
      expect(await match('ws-1', id), isTrue, reason: 'a retry sends the same request, answered once');
      expect(byId.values.map((o) => o.matches.length), [1, 1]);
    });

    test('a bill of another supplier is not matched: the person changed what was proposed', () async {
      final id = await purchases.saveDraft(
        'ws-1',
        'req-2',
        oneLineBill(grossCents: 100000, supplierId: 'sup-other'),
      );
      final match = ExpectedBillMatch(purchases, CommitmentCommands(commitments), [_occ('rent-1', 100000)]);
      expect(await match('ws-1', id), isFalse);
      expect(commitments.occurrencesByLease['lease']!.first.matchedCents, 0);
    });
  });
}
