// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the pure shapes of a seeded purchase document: a line at a French rate, who and when around it, and the
// document itself in its kind and state.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../time/calendar_days.dart';
import '../../data/purchase_exchange_rates.dart';
import 'demo_purchasing_domain.dart';

/// What a line counts: the item it names, how many of it and in which unit.
typedef DemoGoods = ({String item, double quantity, String unit});

/// One line of a document at a French rate (null: the document did not say), classified as [kind] (#3794;
/// `unresolved` while nobody has read it). A line that charges ordered goods says which with [goods].
PurchaseLine demoBought(
  int no,
  String what,
  int gross,
  double? rate, {
  String kind = 'operating',
  DemoGoods? goods,
}) {
  final split = rate == null ? null : vatSplit(gross, rate);
  return PurchaseLine(
    lineNo: no,
    description: what,
    grossCents: gross,
    netCents: split?.netCents,
    taxCents: split?.vatCents,
    taxRatePercent: rate,
    recoverableTaxCents: split?.vatCents,
    recognitionKind: kind,
    serviceId: goods?.item,
    quantity: goods?.quantity ?? 1,
    unit: goods?.unit ?? '',
  );
}

/// #4819 -- how many days a supplier's bill takes to reach the Demo business.
const _billInTransitDays = 3;

/// #4819 -- the date a supplier put on a bill that arrived on [received]: three days before, never in an earlier month
/// (a bill keeps the month its spend is counted in).
DateTime demoSupplierDateOf(DateTime received) {
  final dated = addCalendarDays(received, -_billInTransitDays);
  final firstOfMonth = DateTime(received.year, received.month);
  return dated.isBefore(firstOfMonth) ? firstOfMonth : dated;
}

/// Who and when around a document: its reference, the day it arrived, the supplier and the due date when it has them.
typedef DemoDocumentMeta = ({
  String reference,
  DateTime received,
  Supplier? supplier,
  DateTime? dueOn,
  // the bill a credit note was written for
  String? billId,
});

DemoDocumentMeta demoMeta(
  String reference,
  DateTime received, {
  Supplier? supplier,
  DateTime? dueOn,
  String? billId,
}) => (
  reference: reference,
  received: received,
  supplier: supplier,
  dueOn: dueOn,
  billId: billId,
);

/// A document of [kind] in [state], its category its first line's.
PurchaseDetail demoPurchaseDocument(
  String id,
  PurchaseKind kind,
  PurchaseState state,
  DemoDocumentMeta meta,
  List<PurchaseLine> lines, {
  String currency = DemoPurchaseExchangeRates.spaceCurrency,
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: kind,
    state: state,
    category: lines.first.description,
    reference: meta.reference,
    currency: currency,
    grossCents: lines.fold(0, (s, l) => s + l.grossCents),
    receivedOn: meta.received,
    supplierId:
        meta.supplier?.id, // #4492: the list names the supplier by this id
  ),
  revision: 1,
  lines: lines,
  sources: const [],
  supplierName: meta.supplier?.name,
  supplierNumber: meta.supplier?.number,
  dueOn: meta.dueOn,
  originalDocumentId: meta.billId,
);
