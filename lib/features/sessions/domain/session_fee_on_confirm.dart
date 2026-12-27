// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a confirmed fee statement does about the bill: the app writes one, or the supplier's invoice is awaited. The business
// has a setting for it and each supplier may have a choice of its own.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What confirming a statement does.
enum FeeOnConfirm {
  /// The app writes the bill the fees are owed by.
  writeBill('generate'),

  /// Nothing is owed until the supplier's invoice is linked.
  awaitInvoice('await');

  const FeeOnConfirm(this.wire);

  /// The word the server keeps.
  final String wire;

  /// The one kept as [word]; null for none.
  static FeeOnConfirm? of(String? word) => values.where((v) => v.wire == word).firstOrNull;
}

/// What is kept about one supplier: the choice somebody saved, and whether it has a VAT number.
@immutable
class SupplierFeeTerms {
  const SupplierFeeTerms({this.saved, this.hasVatNumber = false});

  /// Reads the supplier's row.
  factory SupplierFeeTerms.fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'suppliers.fee_on_confirm');
    return SupplierFeeTerms(
      saved: FeeOnConfirm.of(r.stringOrNull('fee_on_confirm')),
      hasVatNumber: r.stringOr('tax_identifier').isNotEmpty || r.stringOr('tax_id_entered').isNotEmpty,
    );
  }

  /// Null while the setting of the business holds.
  final FeeOnConfirm? saved;

  /// Whether the supplier has a VAT number, and so most likely states tax on an invoice of its own.
  final bool hasVatNumber;
}

/// The choice as a person who sets a fee is shown it: the [terms] of the supplier beside the [usual] of the business.
@immutable
class FeeOnConfirmChoice {
  const FeeOnConfirmChoice({required this.terms, required this.usual});

  final SupplierFeeTerms terms;

  /// The setting of the business, which holds for a supplier without a choice.
  final FeeOnConfirm usual;

  /// What holds now.
  FeeOnConfirm get holds => terms.saved ?? usual;

  /// Whether waiting for the invoice is proposed because of the VAT number: a bill the app writes states no tax.
  bool get proposesWaiting => terms.saved == null && terms.hasVatNumber;

  /// What a new fee starts from.
  FeeOnConfirm get proposed => proposesWaiting ? FeeOnConfirm.awaitInvoice : holds;
}
