// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till in the French sales report. The server sorts the receipts and adds them up by day, kind and rate; here each sum
// goes to its flow beside the invoices. A receipt it could not sort stands with the documents that stop the report.
import 'fr_ereporting_capacity.dart';
import 'till_in_returns.dart';

/// Why [receipt] cannot be sorted. A word of a newer server is a line this app cannot read, never a receipt left away.
FrUnresolvedReason _reasonOf(TillReportOpen receipt) => switch (receipt.reason) {
  'till_sale_to_business' => FrUnresolvedReason.tillSaleToBusiness,
  'capacity_unknown' => FrUnresolvedReason.tillCustomerUnknown,
  'goods_zero_rate_unsupported' => FrUnresolvedReason.goodsZeroRateUnsupported,
  'missing_receipt_allocation' => FrUnresolvedReason.missingReceiptAllocation,
  _ => FrUnresolvedReason.unsupportedCommercialLine,
};

/// The receipts of [till] nobody could sort on the days that are [inside] the report. Their id says that they are no invoices.
List<FrUnresolved> frTillUnresolved(TillInReturns till, bool Function(DateTime day) inside) => [
  for (final r in till.open)
    if (inside(r.day)) FrUnresolved(invoiceId: 'till:${r.receiptId}', number: r.number, reasons: [_reasonOf(r)]),
];
