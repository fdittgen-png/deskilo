// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an applied credit note of a supplier did: how much of its bill it settled, how much the supplier owes the
// business since, what is left of that and which later bills used it. The server's twin is
// `purchase_credit_note_json`; the page of the note, the payable of its bill and the list of what suppliers owe read
// the same shape.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One later bill that was settled with what a supplier owes, not taken back since.
class SupplierCreditUse {
  const SupplierCreditUse({
    required this.allocationId,
    required this.obligationId,
    required this.purchaseId,
    required this.reference,
    required this.amountCents,
    this.usedOn,
  });

  /// Reads one entry of `uses`.
  factory SupplierCreditUse.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'supplier credit use');
    return SupplierCreditUse(
      allocationId: r.string('allocation_id'),
      obligationId: r.string('obligation_id'),
      purchaseId: r.string('purchase_id'),
      reference: r.stringOr('reference'),
      amountCents: r.integer('amount_cents'),
      usedOn: DateTime.tryParse(r.stringOr('used_on')),
    );
  }

  /// The settlement to take back when the use was a mistake.
  final String allocationId;

  /// The payable it settled.
  final String obligationId;

  /// The later bill, with its number in [reference].
  final String purchaseId;
  final String reference;
  final int amountCents;
  final DateTime? usedOn;
}

/// An applied credit note and what the supplier owes for it.
class SupplierCredit {
  const SupplierCredit({
    required this.purchaseId,
    required this.reference,
    required this.billId,
    required this.currency,
    required this.appliedCents,
    this.creditId,
    this.owedCents = 0,
    this.leftCents = 0,
    this.uses = const [],
    this.supplierId,
    this.supplierName,
  });

  /// Reads one credit; the supplier is named only in the list of what suppliers owe.
  factory SupplierCredit.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'supplier credit');
    return SupplierCredit(
      purchaseId: r.string('purchase_id'),
      reference: r.stringOr('reference'),
      billId: r.stringOrNull('bill_id'),
      currency: r.string('currency'),
      appliedCents: r.integer('applied_cents'),
      creditId: r.stringOrNull('supplier_credit_id'),
      owedCents: r.integer('owed_cents'),
      leftCents: r.integer('left_cents'),
      uses: [for (final u in r.list('uses')) SupplierCreditUse.fromJson(u)],
      supplierId: r.stringOrNull('supplier_id'),
      supplierName: r.stringOrNull('supplier_name'),
    );
  }

  /// The credit note itself, with the supplier's number for it in [reference].
  final String purchaseId;
  final String reference;

  /// The bill it was set against; null when the document names none.
  final String? billId;
  final String currency;

  /// What it settled of its own bill.
  final int appliedCents;

  /// The id a later bill uses it by; null when the whole note went to its own bill.
  final String? creditId;

  /// What the supplier owed once the note was applied, and what is left of it now.
  final int owedCents;
  final int leftCents;
  final List<SupplierCreditUse> uses;

  final String? supplierId;
  final String? supplierName;

  /// Whether a later bill of the supplier can still use it.
  bool get usable => creditId != null && leftCents > 0;
}

/// What of [credits] a bill of the supplier [supplierId] in [currency] can still use, the oldest first. The server lists
/// what is left with the newest first (supplier_credits_v1).
List<SupplierCredit> usableSupplierCredits(List<SupplierCredit> credits, {required String supplierId, required String currency}) => [
  for (final c in credits.reversed)
    if (c.usable && c.supplierId == supplierId && c.currency == currency) c,
];

/// Settles a part of an open payable with what its supplier owes. [revision] is the payable's, as it was read.
class SupplierCreditCommand {
  const SupplierCreditCommand({
    required this.creditId,
    required this.obligationId,
    required this.revision,
    required this.amountCents,
    required this.requestId,
  });

  final String creditId;
  final String obligationId;
  final int revision;
  final int amountCents;
  final String requestId;
}
