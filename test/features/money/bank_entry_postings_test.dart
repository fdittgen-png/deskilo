// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is booked from a movement of the bank without a bill, in the books: the
// figures are those of the server's own test
// (supabase/tests/database/1378_bank_line_without_bill.sql).
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/posting_rules_bank_entries.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// A book that maps the bank, the costs, the input tax and the revenue, and
/// the roles [more] by their wire names (`fees:bank`).
PostingBook _book([List<String> more = const []]) {
  final wires = ['bank', 'expenses', 'vat_input', 'revenue', ...more];
  BookRole role(String wire) => BookRole.tryFromWire(wire.split(':').first)!;
  return PostingBook(
    issuerSiteId: 'site',
    accounts: [
      for (final w in wires)
        BookAccount(
          id: w,
          workspaceId: 'ws',
          issuerSiteId: 'site',
          code: w,
          name: w,
          type: role(w).type,
          isPosting: true,
          origin: AccountOrigin.manual,
          revision: 1,
        ),
    ],
    mappings: [
      for (final w in wires)
        BookMapping(
          id: w,
          workspaceId: 'ws',
          issuerSiteId: 'site',
          role: role(w),
          qualifier: w.contains(':') ? w.split(':').last : null,
          accountId: w,
          effectiveFrom: DateTime(2020),
          revision: 1,
        ),
    ],
  );
}

/// An entry of [cents] with [tax] of deductible tax, taking [undoes] back; [own] is money of the owner that came in, or
/// went out.
BankEntryToPost _entry(int cents, {int tax = 0, bool income = false, bool charge = true, String? undoes, bool? own}) => (
  id: undoes == null ? '11111111-aaaa' : '22222222-bbbb',
  undoesId: undoes,
  isIncome: income,
  ownMoneyIn: own,
  isBankCharge: charge,
  day: DateTime(2026, 11, 14),
  amountCents: cents,
  deductibleCents: tax,
  vatPercent: tax == 0 ? null : 8.1,
  currency: 'CHF',
  reference: '',
);

/// The lines of the only posting of [e]: "account debit/credit".
List<String> _lines(BankEntryToPost e, PostingBook book) {
  final p = bankEntryPostingsOf(entries: [e], book: book, groupOf: (_) => 'standard').single;
  expect(p.balanced, isTrue);
  expect(p.journal, PostingJournal.bank);
  expect(p.date, DateTime(2026, 11, 14));
  return [for (final l in p.lines) '${l.accountCode} ${l.debit.minor}/${l.credit.minor}'];
}

void main() {
  test('a bank charge is a cost against the bank, and undone the reverse', () {
    expect(_lines(_entry(1890), _book()), ['expenses 1890/0', 'bank 0/1890']);
    expect(_lines(_entry(1890, undoes: '11111111-aaaa'), _book()), ['expenses 0/1890', 'bank 1890/0']);
  });

  test('its deductible tax stands apart from the cost', () {
    expect(_lines(_entry(10810, tax: 810), _book()), ['expenses 10000/0', 'vat_input 810/0', 'bank 0/10810']);
  });

  test('bank charges have the account of the fees of the bank where the book maps it, other costs do not', () {
    final book = _book(['fees:bank']);
    expect(_lines(_entry(1890), book), ['fees:bank 1890/0', 'bank 0/1890']);
    expect(_lines(_entry(1890, charge: false), book), ['expenses 1890/0', 'bank 0/1890']);
    expect(_lines(_entry(1890), _book(['fees:stripe'])), ['expenses 1890/0', 'bank 0/1890']);
  });

  test('interest is other income where the book maps it, else revenue', () {
    expect(_lines(_entry(1240, income: true), _book()), ['bank 1240/0', 'revenue 0/1240']);
    expect(_lines(_entry(1240, income: true), _book(['other_income'])), ['bank 1240/0', 'other_income 0/1240']);
  });

  test('own money stands between the bank and the own account, whichever way it went, and undone the reverse', () {
    final book = _book(['own_money']);
    expect(_lines(_entry(500000, own: true), book), ['bank 500000/0', 'own_money 0/500000']);
    expect(_lines(_entry(80000, own: false), book), ['own_money 80000/0', 'bank 0/80000']);
    expect(_lines(_entry(80000, own: false, undoes: '11111111-aaaa'), book), ['own_money 0/80000', 'bank 80000/0']);
    final posted = bankEntryPostingsOf(
      entries: [_entry(1, own: true), _entry(1, own: false)],
      book: book,
      groupOf: (_) => 'standard',
    );
    expect(posted.map((p) => p.kind), [PostingKind.ownMoneyIn, PostingKind.ownMoneyOut]);
  });

  test('own money has an account for each way where the book maps them, and none is guessed', () {
    final both = _book(['own_money:in', 'own_money:out']);
    expect(_lines(_entry(1, own: true), both), ['bank 1/0', 'own_money:in 0/1']);
    expect(_lines(_entry(1, own: false), both), ['own_money:out 1/0', 'bank 0/1']);
    final none = _book(['other_income']);
    bankEntryPostingsOf(entries: [_entry(1, own: true)], book: none, groupOf: (_) => 'standard');
    expect([for (final b in none.blockers) (b.block, b.subject)], [(PostingBlock.unmappedRole, 'own_money')]);
  });

  test('an entry without a reference of the bank and its undoing carry the same number', () {
    final both = bankEntryPostingsOf(
      entries: [_entry(1890), _entry(1890, undoes: '11111111-aaaa')],
      book: _book(),
      groupOf: (_) => 'standard',
    );
    expect(both.map((p) => p.documentNumber), ['11111111', '11111111']);
    expect(both.map((p) => p.kind), everyElement(PostingKind.bankCost));
  });
}
