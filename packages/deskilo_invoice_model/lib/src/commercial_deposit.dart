// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line has to do with a deposit asked on a quote: the `deposit` member of its commercial facts. The deposit
// invoice asks for it, the final invoice takes it off again, and a credit note keeps the member of the line it credits.
import 'commercial_line_snapshot.dart';
import 'invoice.dart';

/// The things a line can do with a deposit.
enum DepositRole {
  /// The line of a deposit invoice: it asks for the deposit.
  asked('asked'),

  /// The line of a final invoice that takes the deposit off again. Its price is below zero.
  deducted('deducted'),

  /// The line of a final invoice that takes the part paid in advance out of the rate of its day, because the rate changed
  /// since the deposit. Its price is below zero.
  rateOff('rate_off'),

  /// The line beside it that states the same part at the rate it was paid with.
  ratePaid('rate_paid');

  /// Keeps the word the server writes.
  const DepositRole(this.wire);

  /// The word the server writes.
  final String wire;
}

/// The deposit part of a commercial line as the server wrote it.
final class CommercialDeposit {
  /// Keeps [raw], the member as it was read.
  const CommercialDeposit(this.raw);

  /// The member as it was read, so that it is written back unchanged.
  final Object raw;

  /// The value of [key], '' when the member has none or is no map.
  String _text(String key) => switch (raw) {
    final Map<Object?, Object?> m => switch (m[key]) {
      final String s => s.trim(),
      _ => '',
    },
    _ => '',
  };

  /// What the line does with the deposit; null for a word this app does not know, and the line is then no deposit line.
  DepositRole? get role => DepositRole.values.where((r) => r.wire == _text('role')).firstOrNull;

  /// Whether the deposit was asked for goods or for a service: 'goods', 'service', or '' when the line does not say.
  String get asksFor => _text('for');

  /// The id of the deposit invoice a line takes off; '' on every other line.
  String get invoiceId => _text('invoice_id');

  /// The day the money of a deposit came in, on the line of a deposit invoice made after it; null where the deposit was
  /// asked first or the money came in on the day of the invoice.
  DateTime? get receivedOn => DateTime.tryParse(_text('received_on'));
}

/// What a line of an invoice has to do with a deposit.
extension InvoiceLineDeposit on InvoiceLine {
  /// The deposit part of the line, also of one whose other facts this app cannot interpret; null without one.
  CommercialDeposit? get deposit => switch (commercial) {
    final CommercialLineV1 v1 => v1.deposit,
    final CommercialLineUnsupported u => switch (u.raw['deposit']) {
      final Object raw => CommercialDeposit(raw),
      null => null,
    },
    null => null,
  };

  /// Whether the line asks for a deposit.
  bool get asksDeposit => deposit?.role == DepositRole.asked;

  /// Whether the line takes a deposit off, or, on a credit note, gives such a line back. It is a supply taken back,
  /// never money received, also at a rate of zero.
  bool get deductsDeposit => deposit?.role == DepositRole.deducted;

  /// Whether the line restates a part paid in advance, at the rate of the day or at the rate it was paid with: words for
  /// the deposit it names, nothing that was sold beside the other lines.
  bool get restatesPaidPart => deposit?.role == DepositRole.rateOff || deposit?.role == DepositRole.ratePaid;

  /// Whether the line is below zero on an invoice as a supply taken back: the deposit taken off, or the part paid in
  /// advance taken out of the rate of the day. On a credit note it is above zero.
  bool get takesBack => deductsDeposit || deposit?.role == DepositRole.rateOff;
}

/// What an invoice has to do with a deposit.
extension InvoiceDeposit on Invoice {
  /// Whether the document is a deposit invoice. The credit note of one is a credit note.
  bool get isDepositInvoice => !isCreditNote && lines.any((line) => line.asksDeposit);

  /// The day the money of this deposit invoice came in, where it is known and is not the day of the invoice; else null.
  DateTime? get depositReceivedOn =>
      isDepositInvoice ? lines.map((line) => line.deposit?.receivedOn).whereType<DateTime>().firstOrNull : null;

  /// Whether the document is a final invoice: it takes a deposit invoice off.
  bool get isFinalInvoice => deductedInvoiceIds.isNotEmpty;

  /// The ids of the deposit invoices this document takes off, each once; none on a credit note, which names the invoice
  /// it credits instead.
  List<String> get deductedInvoiceIds => isCreditNote
      ? const []
      : {
          for (final line in lines)
            if (line.deductsDeposit) line.deposit!.invoiceId,
        }.toList(growable: false);
}
