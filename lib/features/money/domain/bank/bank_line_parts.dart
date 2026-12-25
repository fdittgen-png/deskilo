// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5202 -- the payments out a movement out carries: one debit may pay several
// bills, and what is left of it is mapped by the next confirmation. #5201 --
// the supplier's bill recorded from a debit with nothing to match, and the
// state it waits in. Each as the server lists it (bank_statement_lines_v1).
// Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../../core/text/collation.dart';
import 'bank_expected.dart';
import 'bank_text.dart';

/// One payment out a movement out carries, first one first.
@immutable
class BankLinePayment {
  const BankLinePayment({
    required this.id,
    required this.amountCents,
    this.payee = '',
    this.reference = '',
    this.billPayment = false,
  });

  factory BankLinePayment.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank payment');
    return BankLinePayment(
      id: r.string('id'),
      amountCents: r.integer('amount_cents'),
      payee: r.stringOr('payee'),
      reference: r.stringOr('reference'),
      billPayment: r.boolOr('bill_payment', fallback: false),
    );
  }

  /// The payment out (outgoing_payments.id).
  final String id;
  final int amountCents;
  final String payee;
  final String reference;

  /// It pays a supplier's bill: its undo may reverse that payment too.
  final bool billPayment;
}

/// Where the bill recorded from a debit stands.
enum BankLineBillState {
  draft,
  pending,
  approved;

  /// The state [wire] names; null for one that frees the line or this build
  /// does not know.
  static BankLineBillState? fromWire(String? wire) =>
      values.where((s) => s.name == wire).firstOrNull;
}

/// #5201 -- the supplier's bill recorded from a debit: the line says it waits,
/// and once approved it is the bill the line pays.
@immutable
class BankLineBill {
  const BankLineBill({
    required this.purchaseId,
    required this.state,
    this.reference = '',
    this.obligationId,
  });

  /// Null for a state this build does not know.
  static BankLineBill? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank line bill');
    final state = BankLineBillState.fromWire(r.stringOrNull('state'));
    if (state == null) return null;
    return BankLineBill(
      purchaseId: r.string('purchase_id'),
      state: state,
      reference: r.stringOr('reference'),
      obligationId: r.stringOrNull('obligation_id'),
    );
  }

  /// The purchase document (purchase_documents.id).
  final String purchaseId;
  final BankLineBillState state;

  /// The supplier's own number of the bill.
  final String reference;

  /// The payable an approved bill has; null before.
  final String? obligationId;
}

/// #5201 -- what the bill dialog proposes from a debit with nothing to match:
/// its amount, its booking day, its text, the name the supplier is found by,
/// and the line the bill will name. The bank's text never fills the bill's
/// reference or its tax. #5203 -- from what a contract expects: its supplier,
/// a title for the period, and the periods it is for ([expected]).
@immutable
class BankBillProposal {
  const BankBillProposal({
    required this.lineId,
    required this.grossCents,
    required this.day,
    this.description = '',
    this.counterpartyName = '',
    this.supplierId,
    this.expected = const [],
    this.text = '',
    this.currency = '',
  });

  /// The debit as the bill of [period]'s supplier, titled [title]: once saved it is matched to [period] and its partner.
  BankBillProposal forPeriod(ExpectedOccurrence period, {required String title}) => BankBillProposal(
    lineId: lineId,
    grossCents: grossCents,
    day: day,
    description: title,
    counterpartyName: period.supplier,
    supplierId: period.supplierId,
    expected: period.together,
    text: text,
    currency: currency,
  );

  /// What [line], money out, proposes: what is left of it, its booking day,
  /// its text and the name it went to.
  factory BankBillProposal.of(StoredBankLineFacts line) => BankBillProposal(
    lineId: line.id,
    grossCents: line.leftCents,
    day: line.bookingDate,
    description: line.remittance.isNotEmpty ? line.remittance : line.reference,
    counterpartyName: line.counterpartyName,
    text: '${line.remittance} ${line.reference} ${line.endToEndId}',
    currency: line.currency,
  );

  final String lineId;
  final int grossCents;
  final DateTime day;
  final String description;
  final String counterpartyName;

  /// #5203 -- the contract's supplier, chosen for the person.
  final String? supplierId;

  /// The periods of a contract the saved bill is matched to; empty for a bill nothing expected.
  final List<ExpectedOccurrence> expected;

  /// Everything the bank wrote on the debit, as the number of an order is looked for in it; empty while the app is filmed.
  final String text;

  /// The currency of the debit; empty for the business's own.
  final String currency;

  /// Whether the bank's words name the document [number].
  bool names(String number) => bankWordsName(text, number);

  /// The one supplier of [suppliers] (id, name) whose name is the line's,
  /// folded; null when none or several. #5203 -- [supplierId] when among them.
  String? supplierAmong(Iterable<({String id, String name})> suppliers) {
    if (supplierId case final id?) return suppliers.any((s) => s.id == id) ? id : null;
    final name = foldForSearch(counterpartyName.trim());
    if (name.isEmpty) return null;
    final same = [for (final s in suppliers) if (foldForSearch(s.name.trim()) == name) s.id];
    return same.length == 1 ? same.single : null;
  }
}

/// The facts of a line a proposal reads.
abstract interface class StoredBankLineFacts {
  String get id;
  int get leftCents;
  String get currency;
  DateTime get bookingDate;
  String get remittance;
  String get reference;
  String get endToEndId;
  String get counterpartyName;
}

/// #5201 -- one bank line as a purchase reads it: the debit a bill was
/// recorded from, or a line that carries a payment of it ([paidCents]).
@immutable
class PurchaseBankLine {
  const PurchaseBankLine({
    required this.id,
    required this.statementId,
    required this.bookingDate,
    required this.amountCents,
    required this.currency,
    this.counterpartyName = '',
    this.reference = '',
    this.paidCents,
  });

  factory PurchaseBankLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'purchase bank line');
    final d = r.dateTime('booking_date');
    return PurchaseBankLine(
      id: r.string('id'),
      statementId: r.string('statement_id'),
      bookingDate: DateTime.utc(d.year, d.month, d.day),
      amountCents: r.integer('amount_cents'),
      currency: r.string('currency'),
      counterpartyName: r.stringOr('counterparty_name'),
      reference: r.stringOr('reference'),
      paidCents: r.intOrNull('paid_cents'),
    );
  }

  final String id;
  final String statementId;
  final DateTime bookingDate;
  final int amountCents;
  final String currency;
  final String counterpartyName;
  final String reference;

  /// What of the purchase this line paid; null for the line it came from.
  final int? paidCents;
}

/// #5201 -- the bank lines of a purchase: the one it was recorded from and
/// those that paid it. Read only; empty for who does not read the bank.
@immutable
class PurchaseBankLines {
  const PurchaseBankLines({this.from, this.paidBy = const []});

  factory PurchaseBankLines.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'purchase bank lines');
    return PurchaseBankLines(
      from: switch (r.raw('from')) {
        null => null,
        final f => PurchaseBankLine.fromJson(f),
      },
      paidBy: [for (final l in r.list('paid_by')) PurchaseBankLine.fromJson(l)],
    );
  }

  final PurchaseBankLine? from;
  final List<PurchaseBankLine> paidBy;

  bool get isEmpty => from == null && paidBy.isEmpty;
}
