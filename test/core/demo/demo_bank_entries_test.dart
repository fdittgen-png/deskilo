// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A cost, a fee of the bank, an income and own money booked from a movement in the Demo: the same figures and the same
// refusals as the server (supabase/tests/database/1378_bank_line_without_bill.sql, 1572_own_money.sql).
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The category of the bank's charges, and one that was retired.
const _charges = ExpenseCategory(id: 'c1', code: 'bank_charges', label: '', sortOrder: 1, builtIn: true, retired: false);
const _old = ExpenseCategory(id: 'c2', code: 'old', label: 'Old', sortOrder: 2, builtIn: false, retired: true);

/// The open invoice [id] of [cents]; its first letter is its customer.
Invoice _invoice(String id, int cents) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: id[0],
  number: id,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: id,
  lines: const [],
  totalCents: cents,
  currency: 'EUR',
  memberName: id[0],
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// That a call is refused with [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late String statement;
  late List<String> ids;
  var request = 0;
  String next() => 'r${request++}';

  // 0: a charge of the month before, 1: this month's, 2: interest, 3: a payout of the cards, 4: another charge by text.
  setUp(() async {
    money = DemoMoney(events: FakeEventRepository(), clock: () => DateTime.utc(2026, 10, 26))
      ..invoices.addAll([_invoice('A1', 16000), _invoice('B1', 7500), _invoice('C1', 1500)]);
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26))
      ..entryCategories = (() async => [_charges, _old])
      ..entryRates = (() async => [(id: 'v81', percent: 8.1, deductiblePct: 100.0)]);
    const lines = [
      (-1890, 9, 'CH1', 'Charge 09/2026'),
      (-1890, 10, 'CH1', 'Account 10'),
      (320, 10, 'CH1', 'Interest'),
      (24500, 10, '', 'Cards'),
      (-500, 10, '', 'CHARGE 10/2026'),
    ];
    statement = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, (cents, month, iban, text)) in lines.indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, month, 20),
              valueDate: DateTime.utc(2026, month, 21),
              amountCents: cents,
              currency: 'EUR',
              transactionId: 'T$i',
              counterpartyIban: iban,
              remittance: text,
            ),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'bank.xml',
    )).statementId;
    ids = bank.allLinesOf(statement);
  });

  /// Movement [i] as its reader reads it now.
  Future<StoredBankLine> line(int i) async => (await bank.fetchLines(statement))[i];

  /// Books movement [i] as a cost of the bank, or as [fee], or as an income.
  Future<BankLineStatus?> book(int i, {String? category = 'c1', String? rate, int? fee, String? id}) => bank.bookLine(
    ids[i], note: ' n ', requestId: id ?? next(), categoryId: category, vatRateId: rate, feeCents: fee);

  test('a charge is booked once, is in the books of its day, and is undone', () async {
    expect(await book(1, id: 'same'), BankLineStatus.reconciled);
    expect(await book(1, id: 'same'), BankLineStatus.reconciled);
    await expectLater(book(0, id: 'same'), _refused(DkCode.dkg30));
    final booked = (await line(1)).booked.entries.single;
    expect((booked.kind, booked.amountCents, booked.note, booked.categoryCode), (BankEntryKind.cost, 1890, 'n', 'bank_charges'));
    expect(money.bankEntries.single.day, DateTime.utc(2026, 10, 21));
    await expectLater(book(1), _refused(DkCode.dkb01));
    await expectLater(bank.unbookLine(ids[1], reason: ' ', requestId: next()), _refused(DkCode.dkb02));
    expect(await bank.unbookLine(ids[1], reason: 'wrong', requestId: next()), BankLineStatus.open);
    expect((await line(1)).leftCents, 1890);
    expect(money.bankEntries.last.undoesId, booked.id);
    await expectLater(bank.unbookLine(ids[1], reason: 'again', requestId: next()), _refused(DkCode.dkb01));
  });

  test('the category, the rate, the limit, the right and the closed period are refused with their codes', () async {
    await expectLater(book(1, category: 'c2'), _refused(DkCode.dkx01));
    await expectLater(book(1, category: null), _refused(DkCode.dkx01));
    await expectLater(book(1, rate: 'none'), _refused(DkCode.dkv02));
    await expectLater(book(1, fee: 100), _refused(DkCode.dkb02));
    bank.requireCostAlone = (cents) async => throw PostgrestException(message: '$cents', code: DkCode.dkx11);
    await expectLater(book(1), _refused(DkCode.dkx11));
    bank.mayPaySuppliers = () => false;
    await expectLater(book(1), _refused(DkCode.dkn01));
    bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await expectLater(book(2, category: null), _refused(DkCode.dkb08));
    expect(money.bankEntries, isEmpty);
  });

  test('a rate splits the cost into net and tax', () async {
    await book(1, rate: 'v81');
    expect((await line(1)).booked.entries.single.taxCents, 142);
    expect(money.bankEntries.single.deductibleCents, 142);
  });

  test('interest is an income without category and VAT, and no other end works beside it', () async {
    await expectLater(book(2), _refused(DkCode.dkb02));
    await expectLater(book(2, category: null, rate: 'v81'), _refused(DkCode.dkb02));
    expect(await book(2, category: null), BankLineStatus.matched);
    expect((await line(2)).booked.entries.single.kind, BankEntryKind.income);
    expect((await line(2)).spentElsewhereCents, 0);
    await expectLater(bank.takeAsPayment(ids[2], memberId: 'A', requestId: next()), _refused(DkCode.dkb01));
    await expectLater(
      bank.allocateLine(ids[2], parts: [(invoiceId: 'A1', amountCents: 320, dueCents: 16000)], note: '', requestId: next()),
      _refused(DkCode.dkb01),
    );
  });

  test('with the fee of 5.00 the 245.00 pay invoices of 250.00, and the fee stays while they need it', () async {
    await expectLater(book(3, fee: 24501), _refused(DkCode.dkb02));
    expect(await book(3, fee: 500), BankLineStatus.open);
    expect((await line(3)).leftOnLineCents, 25000);
    await expectLater(
      bank.setAside(ids[3], kind: BankSetAsideKind.private, note: '', requestId: next()),
      _refused(DkCode.dkb01),
    );
    final status = await bank.allocateLine(
      ids[3],
      parts: [
        (invoiceId: 'A1', amountCents: 16000, dueCents: 16000),
        (invoiceId: 'B1', amountCents: 7500, dueCents: 7500),
        (invoiceId: 'C1', amountCents: 1500, dueCents: 1500),
      ],
      note: '',
      requestId: next(),
    );
    expect(status, BankLineStatus.matched);
    expect(((await line(3)).leftOnLineCents, (await line(3)).spentElsewhereCents), (0, 0));
    await expectLater(bank.unbookLine(ids[3], reason: 'no fee', requestId: next()), _refused(DkCode.dkb04));
    await bank.unallocateLine(ids[3], invoiceId: 'C1', reason: 'wrong', requestId: next());
    expect((await line(3)).leftOnLineCents, 1500);
    expect(await bank.unbookLine(ids[3], reason: 'no fee', requestId: next()), BankLineStatus.recorded);
    expect((await line(3)).leftOnLineCents, 1000);
  });

  test('the costs of one movement count together, and one of several fees is named to be undone', () async {
    final asked = <int>[];
    bank.requireCostAlone = (cents) async => asked.add(cents);
    await book(3, fee: 500);
    await book(3, fee: 300);
    expect(asked, [500, 800], reason: 'a second person is asked for what all of them come to');
    await expectLater(bank.unbookLine(ids[3], reason: 'which?', requestId: next()), _refused(DkCode.dkb02));
    final second = (await line(3)).booked.entries.last;
    await bank.unbookLine(ids[3], reason: 'this one', requestId: next(), entryId: second.id);
    expect((await line(3)).booked.feeCents, 500);
  });

  test('a note that is too long and a day in a closed period leave the books as they are', () async {
    await expectLater(
      bank.bookLine(ids[1], note: 'n' * 301, requestId: next(), categoryId: 'c1'),
      _refused(DkCode.dkb02),
    );
    expect(money.bankEntries, isEmpty);
    await book(1);
    bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await expectLater(bank.unbookLine(ids[1], reason: 'late', requestId: next()), _refused(DkCode.dkb06));
    expect(money.bankEntries, hasLength(1));
  });

  test('a movement to clarify stays open with its note, and loses it with its end', () async {
    final status = await bank.setAside(ids[1], kind: BankSetAsideKind.toClarify, note: 'whose?', requestId: next());
    expect(status, BankLineStatus.open);
    expect(((await line(1)).isToDo, (await line(1)).booked.toClarify?.note), (true, 'whose?'));
    await book(1);
    expect((await line(1)).booked.toClarify, isNull);
  });

  test('an equal movement is proposed what the last one ended as, by account, then by text', () async {
    expect(await bank.fetchLastTime(statement), isEmpty);
    await book(0);
    final last = await bank.fetchLastTime(statement);
    expect(last.keys, {ids[1], ids[4]});
    expect((last[ids[1]]!.reason, last[ids[4]]!.reason), (BankLastReason.iban, BankLastReason.text));
    expect((last[ids[1]]!.categoryId, last[ids[1]]!.day), ('c1', DateTime.utc(2026, 9, 21)));
    bank.entryCategories = () async => [_charges.copyWith(retired: true)];
    expect((await bank.fetchLastTime(statement))[ids[1]]!.canRepeat, isFalse);
  });

  group('own money', () {
    /// Books what is left of movement [i] as own money.
    Future<BankLineStatus?> own(int i, {String? id}) =>
        bank.bookOwnMoney(ids[i], note: ' n ', requestId: id ?? next());

    test('is put in or taken out once, whatever the limit of a cost, and undone', () async {
      bank.requireCostAlone = (cents) async => throw PostgrestException(message: '$cents', code: DkCode.dkx11);
      expect(await own(3, id: 'same'), BankLineStatus.matched);
      expect(await own(3, id: 'same'), BankLineStatus.matched);
      await expectLater(book(3, category: null, id: 'same'), _refused(DkCode.dkg30));
      expect(await own(1), BankLineStatus.reconciled);
      expect([for (final e in money.bankEntries) (e.ownMoneyIn, e.isIncome, e.amountCents)], [(true, false, 24500), (false, false, 1890)]);
      final booked = (await line(1)).booked.entries.single;
      expect((booked.kind, booked.note, booked.categoryId, booked.taxCents), (BankEntryKind.own, 'n', null, 0));
      expect(((await line(1)).leftCents, (await line(3)).leftOnLineCents), (0, 0));
      await bank.unbookLine(ids[3], reason: 'a loan', requestId: next());
      expect((await line(3)).status, BankLineStatus.open);
      expect((money.bankEntries.last.undoesId, money.bankEntries.last.ownMoneyIn), (money.bankEntries.first.id, true));
    });

    test('is refused without the right and in a closed period', () async {
      bank.mayUnmatch = () => false;
      await expectLater(own(3), _refused(DkCode.dkn01));
      bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
      await expectLater(own(1), _refused(DkCode.dkb08));
      expect(money.bankEntries, isEmpty);
    });

    test('is what a movement set aside as private may become, and no other one set aside', () async {
      await bank.setAside(ids[1], kind: BankSetAsideKind.private, note: '', requestId: next());
      await bank.setAside(ids[4], kind: BankSetAsideKind.tax, note: '', requestId: next());
      expect(money.bankEntries, isEmpty);
      await expectLater(book(1), _refused(DkCode.dkb01));
      await expectLater(own(4), _refused(DkCode.dkb01));
      expect(await own(1), BankLineStatus.reconciled);
      expect(((await line(1)).setAside, (await line(4)).setAside?.kind), (null, BankSetAsideKind.tax));
      expect(money.bankEntries.single.amountCents, 1890);
    });

    test('the transfer between two own accounts of the same amount books nothing beside it', () async {
      final other = (await bank.importStatement(
        'ws-1',
        statement: BankStatement(
          format: BankFileFormat.camt054,
          account: 'DE89370400440532013000',
          currency: 'EUR',
          lines: [
            BankLine(
              position: 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 21),
              amountCents: -24500,
              currency: 'EUR',
              transactionId: 'X1',
              remittance: 'to the other account',
            ),
          ],
        ),
        sourceSha256: 'f' * 64,
        fileName: 'other.xml',
      )).statementId;
      final out = bank.allLinesOf(other).single;
      await bank.pairLines(out, otherLineId: ids[3], requestId: next());
      expect(money.bankEntries, isEmpty);
      await expectLater(own(3), _refused(DkCode.dkb01));
      expect(await own(2), BankLineStatus.matched);
      expect([for (final e in money.bankEntries) (e.ownMoneyIn, e.amountCents)], [(true, 320)]);
    });

    test('an equal movement is offered it too, and one the other way is not', () async {
      await own(0);
      final last = await bank.fetchLastTime(statement);
      expect((last[ids[1]]!.kind, last[ids[1]]!.canRepeat, last[ids[2]]), (BankEntryKind.own, true, null));
    });
  });

  group('a payment the customer declared, beside a fee', () {
    // The customer A declared the 245.00 of movement 3; the bank kept 5.00, which pay a part of the invoice of C.
    setUp(() async {
      money.ledger.add(LedgerEntry(
        id: 'p1',
        memberId: 'A',
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: 24500,
        description: 'declared',
        period: '2026-10',
        createdAt: DateTime.utc(2026, 10, 20),
      ));
      bank.declaredPayments.add((
        payment: const DeclaredPayment(id: 'p1', memberId: 'A', payer: 'A', amountCents: 24500),
        currency: 'EUR',
      ));
      await bank.attachDeclared(ids[3], paymentLedgerId: 'p1', requestId: next());
      await book(3, fee: 500);
    });

    test('is not taken back when the last invoice it paid is undone', () async {
      await bank.allocateLine(
        ids[3], parts: [(invoiceId: 'A1', amountCents: 16000, dueCents: 16000)], note: '', requestId: next());
      await bank.unallocateLine(ids[3], invoiceId: 'A1', reason: 'wrong', requestId: next());
      expect(money.ledger.where((e) => e.id == 'p1'), hasLength(1));
      expect((await line(3)).declaredPayment?.id, 'p1');
    });

    test('is detached only when no payment of another customer stands beside it', () async {
      await bank.allocateLine(
        ids[3], parts: [(invoiceId: 'C1', amountCents: 500, dueCents: 1500)], note: '', requestId: next());
      await expectLater(bank.unmatchIn(ids[3], reason: 'wrong', requestId: next()), _refused(DkCode.dkb04));
      await bank.unallocateLine(ids[3], invoiceId: 'C1', reason: 'wrong', requestId: next());
      expect(await bank.unmatchIn(ids[3], reason: 'wrong', requestId: next()), BankLineStatus.open);
    });
  });
}
