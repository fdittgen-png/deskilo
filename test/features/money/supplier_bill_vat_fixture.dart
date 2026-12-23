// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills and credit notes of pgTAP 979_supplier_bill_vat.sql, built for the app's own rules.
import 'package:deskilo/features/money/domain/purchase.dart';

/// A line of [gross] with [tax] at [rate], of which [deductible] may be deducted.
PurchaseLine billLine(int gross, int tax, double? rate, int? deductible, {bool service = false}) => PurchaseLine(
  lineNo: 1,
  description: 'Line',
  grossCents: gross,
  netCents: gross - tax,
  taxCents: tax,
  taxRatePercent: rate,
  recoverableTaxCents: deductible,
  recognitionKind: 'operating',
  isService: service,
);

/// An approved bill or credit note [ref] of [day], settled by [paid] in the order they were recorded.
PurchaseDetail supplierBill(
  String ref,
  DateTime? day,
  List<PurchaseLine> lines, {
  PurchaseKind kind = PurchaseKind.bill,
  String currency = 'EUR',
  DateTime? approved,
  bool waits = true,
  List<PurchaseSource> sources = const [],
  List<(int cents, DateTime day)> paid = const [],
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: ref,
    kind: kind,
    state: PurchaseState.approved,
    category: '',
    reference: ref,
    currency: currency,
    grossCents: lines.fold(0, (s, l) => s + l.grossCents),
    originalDate: day,
  ),
  revision: 1,
  lines: lines,
  sources: sources,
  obligations: [
    if (kind == PurchaseKind.bill)
      PurchaseObligation(
        id: 'owed-$ref',
        purchaseId: ref,
        creditorKind: CreditorKind.supplier,
        creditorId: 'supplier-1',
        amountCents: lines.fold(0, (s, l) => s + l.grossCents),
        currency: currency,
        appliedCents: 0,
        remainingCents: 0,
      ),
  ],
  booking: PurchaseBooking(
    bookedOn: day ?? approved,
    serviceTaxWaits: waits,
    creditApplied: kind == PurchaseKind.creditNote,
    settlements: [for (final (cents, on) in paid) (day: on, amountCents: cents)],
  ),
);
