// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The postings of what was booked from a movement of the bank without a bill
// or an invoice: a cost, the fee the bank kept, an income, own money.
//
//   * cost and fee: Dr the cost and its deductible tax / Cr bank. The charges
//     of the bank go to `fees:bank` where the book maps it, every other cost
//     and an unmapped book to `expenses`.
//   * income: Dr bank / Cr `other_income` where the book maps it, else
//     `revenue`.
//   * the owner's own money: Dr bank / Cr `own_money` where it came in, the
//     reverse where it went out; with the qualifier `in` or `out` where the
//     book has an account for each. It is no result, and no other account
//     stands in for one nobody chose.
//   * an entry that takes another one back books the reverse on its day.
//
// The server engine (`compute_postings`) is held to this unit: pgTAP
// 1378_bank_line_without_bill.sql books the figures of its test.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'posting_rules.dart';

/// One entry of a movement of the bank, as the books read it. [undoesId] names
/// the entry this one takes back; [isBankCharge] says that its category is the
/// built-in one of the bank's charges; [ownMoneyIn] says of the owner's own
/// money whether the movement brought it in, null for a cost or an income.
typedef BankEntryToPost = ({
  String id,
  String? undoesId,
  bool isIncome,
  bool? ownMoneyIn,
  bool isBankCharge,
  DateTime day,
  int amountCents,
  int deductibleCents,
  num? vatPercent,
  String currency,
  String reference,
});

/// The postings of [entries] on [book], in their order; [groupOf] names the
/// rate group of a rate (the tax reference's `rate` rows, category S).
List<Posting> bankEntryPostingsOf({
  required List<BankEntryToPost> entries,
  required PostingBook book,
  required String Function(num percent) groupOf,
}) => [for (final e in entries) _entry(e, book, groupOf)];

/// The number an entry is found by: the bank's reference, else the start of
/// the id of the entry, the same for the one that takes it back.
String _numberOf(BankEntryToPost e) {
  final id = e.undoesId ?? e.id;
  return e.reference.isNotEmpty ? e.reference : id.substring(0, id.length.clamp(0, 8));
}

/// The posting of [e] on its day.
Posting _entry(BankEntryToPost e, PostingBook book, String Function(num percent) groupOf) {
  final sign = e.undoesId == null ? 1 : -1;
  AccountingAmount amount(int minor) => AccountingAmount(e.currency, sign * minor);
  PostingLine? line(BookRole role, int minor, {required bool debitSide, String? qualifier}) => minor == 0
      ? null
      : postingLine(
          role,
          book.code(role, e.day, qualifier: qualifier),
          amount(minor),
          debitSide: debitSide,
          qualifier: qualifier,
        );
  final costRole = e.isBankCharge
      ? book.goodsRole(BookRole.fees, BookRole.expenses, e.day, qualifier: 'bank')
      : BookRole.expenses;
  final own = e.ownMoneyIn;
  final group = e.deductibleCents == 0 || e.vatPercent == null ? '' : groupOf(e.vatPercent!);
  return Posting(
    journal: PostingJournal.bank,
    date: e.day,
    kind: switch (own) {
      true => PostingKind.ownMoneyIn,
      false => PostingKind.ownMoneyOut,
      null => e.isIncome ? PostingKind.bankIncome : PostingKind.bankCost,
    },
    documentId: e.id,
    documentNumber: _numberOf(e),
    valueDate: e.day,
    bankReference: e.reference,
    lines: own != null
        ? [
            ?line(own ? BookRole.bank : BookRole.ownMoney, e.amountCents, debitSide: true, qualifier: own ? null : 'out'),
            ?line(own ? BookRole.ownMoney : BookRole.bank, e.amountCents, debitSide: false, qualifier: own ? 'in' : null),
          ]
        : e.isIncome
        ? [
            ?line(BookRole.bank, e.amountCents, debitSide: true),
            ?line(
              book.goodsRole(BookRole.otherIncome, BookRole.revenue, e.day),
              e.amountCents,
              debitSide: false,
            ),
          ]
        : [
            ?line(
              costRole,
              e.amountCents - e.deductibleCents,
              debitSide: true,
              qualifier: costRole == BookRole.fees ? 'bank' : null,
            ),
            ?line(
              BookRole.vatInput,
              e.deductibleCents,
              debitSide: true,
              qualifier: group.isEmpty ? null : group,
            ),
            ?line(BookRole.bank, e.amountCents, debitSide: false),
          ],
  );
}
