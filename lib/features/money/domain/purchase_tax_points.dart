// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax of a supplier's bill or credit note: what keeps it out of the return, and the day each part of it counts. The
// ledger and the return both read it here, so they agree. The server's twins are `purchase_tax_lines` and
// `purchase_tax_points`; the figures of pgTAP 979 hold both.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase.dart';

/// Why the return leaves the tax of a bill out, in the order the server checks.
enum VatLeftOutReason {
  inputVatOff('input_vat_off'),
  noRate('no_rate'),
  noShare('no_share'),
  taxNotRate('tax_not_rate'),
  noExchangeRate('no_exchange_rate'),
  noDate('no_date');

  const VatLeftOutReason(this.wire);

  /// The word the server sends.
  final String wire;

  /// The reason named [wire]; null for a word this app does not know.
  static VatLeftOutReason? fromWire(String wire) => values.where((r) => r.wire == wire).firstOrNull;

  /// Whether the ledger leaves the bill out too, until its tax is stated.
  bool get blocksLedger => this == noRate || this == noShare || this == taxNotRate;
}

/// One part of the tax of a purchase on the day it counts, in the currency of the business. Negative on a credit note.
/// [part] is the lowest number, as recorded, of the settlements of that day; [released] marks tax that waited for them.
typedef PurchaseTaxPoint = ({
  DateTime on,
  double percent,
  String category,
  int netCents,
  int deductibleCents,
  int part,
  bool released,
});

/// Whether [d] is an approved bill or credit note whose tax is counted by the document itself. One that a confirmed
/// expense carries counts there, once.
bool countsPurchaseTax(PurchaseDetail d) =>
    d.summary.state == PurchaseState.approved &&
    d.summary.kind != PurchaseKind.memberReceipt &&
    !d.sources.any((s) => s.kind == 'expense_event' && s.role == 'origin');

/// Whether [tax] is more than one cent away from what [percent] gives on [gross]: a supplier rounds in a way of its own.
bool purchaseTaxOffRate(int gross, double percent, int tax) =>
    (tax - (gross - vatSplit(gross, percent).netCents)).abs() > 1;

/// Whether the tax of [line] of [d] waits on the pending account until the document is settled.
bool purchaseTaxWaits(PurchaseDetail d, PurchaseLine line) =>
    line.isService && d.booking.serviceTaxWaits && countsPurchaseTax(d);

/// What keeps the tax of [d] out of the return, or null. One line that cannot be counted keeps the whole document out.
/// [rate] is the rate recorded for a document in another currency than [functional].
VatLeftOutReason? purchaseTaxProblem(PurchaseDetail d, {String? functional, FxRate? rate}) {
  final taxed = _taxed(d);
  if (taxed.isEmpty) return null;
  if (taxed.any((l) => (l.taxRatePercent ?? 0) <= 0)) return VatLeftOutReason.noRate;
  if (taxed.any((l) => l.recoverableTaxCents == null)) return VatLeftOutReason.noShare;
  if (taxed.any((l) => purchaseTaxOffRate(l.grossCents, l.taxRatePercent!, l.taxCents!))) {
    return VatLeftOutReason.taxNotRate;
  }
  return _foreign(d, functional) && !_fits(d, functional, rate) ? VatLeftOutReason.noExchangeRate : null;
}

/// The parts of the tax of [d] with the day each counts; none for a document [purchaseTaxProblem] names or one without
/// a day. A line that waits counts by the share of every settlement, rounded on the sum so far, so that all parts
/// together are exactly the tax and a later settlement never changes an earlier part.
List<PurchaseTaxPoint> purchaseTaxPointsOf(PurchaseDetail d, {String? functional, FxRate? rate}) {
  final day = d.bookedOn;
  if (day == null || !countsPurchaseTax(d) || purchaseTaxProblem(d, functional: functional, rate: rate) != null) {
    return const [];
  }
  final sign = d.summary.kind == PurchaseKind.creditNote ? -1 : 1;
  int inBooks(int cents) =>
      sign *
      (_foreign(d, functional)
          ? convert(AccountingAmount(d.summary.currency.toUpperCase(), cents), rate, RoundingPolicy.halfUp).minor
          : cents);
  final shares = _settledShares(d, day);
  return [
    for (final l in _taxed(d))
      if ((
            net: inBooks(l.netCents ?? l.grossCents - l.taxCents!),
            tax: inBooks(l.recoverableTaxCents!),
            category: l.purpose == PurchasePurpose.asset ? 'asset' : 'S',
          )
          case (:final net, :final tax, :final category))
        if (purchaseTaxWaits(d, l))
          for (final s in shares)
            (
              on: s.on,
              percent: l.taxRatePercent!,
              category: category,
              netCents: _share(net, s.upto, d.grossCents) - _share(net, s.before, d.grossCents),
              deductibleCents: _share(tax, s.upto, d.grossCents) - _share(tax, s.before, d.grossCents),
              part: s.part,
              released: true,
            )
        else
          (
            on: day,
            percent: l.taxRatePercent!,
            category: category,
            netCents: net,
            deductibleCents: tax,
            part: 1,
            released: false,
          ),
  ];
}

/// The lines of [d] that carry tax.
List<PurchaseLine> _taxed(PurchaseDetail d) => [
  for (final l in d.lines)
    if ((l.taxCents ?? 0) > 0) l,
];

/// Whether [d] is in another currency than [functional].
bool _foreign(PurchaseDetail d, String? functional) =>
    functional != null &&
    d.summary.currency.isNotEmpty &&
    d.summary.currency.toUpperCase() != functional.toUpperCase();

/// Whether [rate] converts the currency of [d] to [functional].
bool _fits(PurchaseDetail d, String? functional, FxRate? rate) =>
    rate != null &&
    functional != null &&
    rate.base.toUpperCase() == d.summary.currency.toUpperCase() &&
    rate.quote.toUpperCase() == functional.toUpperCase();

/// How much of [d] was settled before and with each settlement, as recorded, never more than its amount. A settlement
/// dated before [day], the document's own, counts on [day]: nothing is deducted before the bill is there.
List<({DateTime on, int before, int upto, int part})> _settledShares(PurchaseDetail d, DateTime day) {
  final gross = d.grossCents;
  if (gross <= 0) return const [];
  final lowest = <DateTime, int>{};
  final out = <({DateTime on, int before, int upto, int part})>[];
  var sum = 0;
  for (final (n, s) in d.booking.settlements.indexed) {
    final on = s.day.isBefore(day) ? day : s.day;
    final before = sum;
    sum += s.amountCents;
    out.add((
      on: on,
      before: before < gross ? before : gross,
      upto: sum < gross ? sum : gross,
      part: lowest.putIfAbsent(on, () => n + 1),
    ));
  }
  return out;
}

/// [cents] times [settled] over [gross], rounded half away from zero.
int _share(int cents, int settled, int gross) =>
    cents.sign * ((2 * cents.abs() * settled + gross) ~/ (2 * gross));
