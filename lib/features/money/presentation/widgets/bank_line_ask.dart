// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a decision on a movement of the bank reads, handed from the page that
// shows the movement to the dialogs that ask about it (bank_line_decisions.dart).
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import 'bank_entry_undo.dart' show BankEntryUndoing;
import 'bank_line_ends.dart';
import 'bank_review_sending.dart';
import 'recurring_cost_form.dart';

/// What a decision on a line reads: the [item], the [commands] that write it,
/// [page] what the review of money in needs of the page,
/// [proposed] the invoice chosen beside it at the desk, [names] the members'
/// names for a payment that names none, and #5201 [bills] the space and
/// whether the person records supplier bills.
class BankLineAsk {
  const BankLineAsk({
    required this.commands,
    required this.item,
    required this.page,
    this.proposed,
    this.names = const {},
    this.bills,
    this.canMatch = true,
    this.credit,
    this.deposit,
    this.cards = false,
    this.recorded = false,
    this.ends = false,
    this.recurring,
    this.before,
  });

  final BankImportCommands commands;
  final BankWorkItem item;
  final BankReviewPage page;
  final String? proposed;
  final Map<String, String> names;
  final ({String workspaceId, bool canRecordBill})? bills;

  /// The person may match money in to customers' invoices.
  final bool canMatch;

  /// The supplier's credit chosen beside the movement at the desk: matched at once.
  final SupplierRefund? credit;

  /// The cash of a till chosen there: matched at once.
  final TillDeposit? deposit;

  /// The card sales of the tills were chosen there.
  final bool cards;

  /// The payments recorded by hand that the movement pays out were chosen there.
  final bool recorded;

  /// Beside the movement at the desk the person said that it is no invoice: the review is left out.
  final bool ends;

  /// The way to a new recurring cost; null when the person may not enter one.
  final RecurringCostFlow? recurring;

  /// What an equal movement ended as last time; null when nothing is offered.
  final BankEndBefore? before;

  StoredBankLine get line => item.line;

  /// What the undoing of an entry of the movement needs.
  BankEntryUndoing get undoing => (commands: commands, page: page);

  /// The same question about [now], the movement as it was read again.
  BankLineAsk about(BankWorkItem now) => BankLineAsk(
    commands: commands,
    item: now,
    page: page,
    names: names,
    bills: bills,
    canMatch: canMatch,
    recurring: recurring,
    before: before,
  );
}
