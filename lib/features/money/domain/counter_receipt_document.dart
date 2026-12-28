// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4184 (CS1) -- the versioned reader of a frozen counter receipt, the app's twin of the server's
// `counter_receipt_decode`. A finalized receipt is an immutable document (`counter_receipts.frozen`): this reader
// reads version 1 and refuses any other version rather than guess it, and it reads only the keys version 1 defines,
// so a later writer's added keys are ignored. The document is shown as the server froze it: the reader prices
// nothing, and a document whose lines, tax breakdown and totals do not agree is said to disagree, never repaired.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack, lineTracksOf;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/failure/app_failure.dart' show TypedRefusal;

import 'counter_book.dart' show CounterBookTender;
import 'counter_receipt_tse.dart';
import 'counter_till.dart';

/// The frozen document is not one this reader knows: another version, or a version 1 missing what it must carry.
class CounterReceiptUnreadable implements TypedRefusal {
  const CounterReceiptUnreadable(this.why);

  /// `version <n>` for a version this reader does not know, else the missing part.
  final String why;

  @override
  String toString() => 'CounterReceiptUnreadable($why)';
}

/// A minor-unit amount the server froze: a decimal string inside `commercial.amounts` and the totals.
int _minor(JsonReader r, String key) {
  final value = r.raw(key);
  final parsed = value is int ? value : int.tryParse('${value ?? ''}');
  if (parsed == null) throw CounterReceiptUnreadable('${r.context}.$key');
  return parsed;
}

/// One line of the receipt, as frozen (the `commercial` v1 facts of the standalone invoice's lines).
class CounterReceiptLine {
  const CounterReceiptLine({
    required this.label,
    required this.quantity,
    required this.unit,
    required this.vatPercent,
    required this.netMinor,
    required this.taxMinor,
    required this.grossMinor,
    this.returned = false,
    this.tracks = const [],
    this.ageChecked,
  });

  final String label;

  /// #4573 -- the minimum age the cashier confirmed the customer has, frozen with the line; null for an item without one.
  final int? ageChecked;

  /// #4436 -- the track IDs this goods line took, frozen with the receipt (0939); none for a line of no traced goods.
  final List<LineTrack> tracks;

  /// #4478 -- a deposit brought back: its amounts are below zero and it is taken off the sale.
  final bool returned;

  /// The exact quantity, as the server wrote it (`0.35`).
  final String quantity;

  /// The unit's label (`kg`), empty when the line has none.
  final String unit;

  /// The VAT percent as written (`20`, `5.5`).
  final String vatPercent;
  final int netMinor;
  final int taxMinor;
  final int grossMinor;

  factory CounterReceiptLine._read(Object? json) {
    final r = JsonReader.of(json, context: 'counter_receipt.lines');
    final commercial = r.objectOrAbsent('commercial');
    final amounts = commercial.objectOrAbsent('amounts');
    return CounterReceiptLine(
      label: r.stringOr('label'),
      quantity: commercial.textOrAbsent('quantity') ?? '1',
      unit: commercial.objectOrAbsent('unit').textOrAbsent('label') ?? '',
      vatPercent: '${r.raw('vat_percent') ?? ''}',
      netMinor: _minor(amounts, 'net_minor'),
      taxMinor: _minor(amounts, 'tax_minor'),
      grossMinor: _minor(amounts, 'gross_minor'),
      returned: r.isTrue('returned'),
      tracks: lineTracksOf(r.raw('tracks')),
      ageChecked: r.objectOrAbsent('age_confirmed').intOrAbsent('min_age'),
    );
  }
}

/// One rate of the tax breakdown.
class CounterReceiptTax {
  const CounterReceiptTax({required this.percent, required this.netMinor, required this.taxMinor, required this.grossMinor});

  final String percent;

  /// The rate as a number, for the language to write it; null when the frozen text is not one.
  num? get rate => num.tryParse(percent);
  final int netMinor;
  final int taxMinor;
  final int grossMinor;

  factory CounterReceiptTax._read(Object? json) {
    final r = JsonReader.of(json, context: 'counter_receipt.tax_breakdown');
    return CounterReceiptTax(
      percent: '${r.raw('percent') ?? ''}',
      netMinor: _minor(r, 'net_minor'),
      taxMinor: _minor(r, 'tax_minor'),
      grossMinor: _minor(r, 'gross_minor'),
    );
  }
}

/// The country operation the receipt was issued under, with its specification: the evidence the document carries.
class CounterReceiptOperation {
  const CounterReceiptOperation({
    required this.country,
    required this.operation,
    required this.regime,
    required this.specification,
    required this.specificationVersion,
    required this.effectiveFrom,
    required this.adapter,
    required this.confirmed,
  });

  final String country;
  final String operation;

  /// The owner's declaration the receipt was issued under: `none` or `register_required`.
  final String regime;
  final String specification;
  final String specificationVersion;
  final String effectiveFrom;
  final String adapter;

  /// Whether a tax professional confirmed the registry row (none has yet).
  final bool confirmed;

  factory CounterReceiptOperation._read(JsonReader r) => CounterReceiptOperation(
    country: r.textOrAbsent('country') ?? '',
    operation: r.textOrAbsent('operation') ?? '',
    regime: r.textOrAbsent('regime') ?? '',
    specification: r.textOrAbsent('specification') ?? '',
    specificationVersion: r.textOrAbsent('specification_version') ?? '',
    effectiveFrom: r.textOrAbsent('effective_from') ?? '',
    adapter: r.textOrAbsent('adapter') ?? '',
    confirmed: r.isTrue('confirmed'),
  );
}

/// The receipt a correction cites: a correction is a new receipt, never an edited one.
class CounterReceiptCorrects {
  const CounterReceiptCorrects({required this.receiptId, required this.number, required this.reason});

  final String receiptId;
  final String number;
  final String reason;
}

/// The invoice a receipt of kind `payment` belongs to: money taken for it, or that money given back.
class CounterReceiptInvoicePayment {
  const CounterReceiptInvoicePayment({required this.invoiceNumber, required this.takenBack});

  final String invoiceNumber;

  /// The receipt gives the payment back: its amounts go out of the drawer.
  final bool takenBack;

  /// The payment a receipt of kind `payment` states; null for a sale or a correction.
  static CounterReceiptInvoicePayment? _read(JsonReader r) {
    if (r.textOrAbsent('kind') != 'payment') return null;
    final back = r.objectOrNull('reverses');
    return CounterReceiptInvoicePayment(
      invoiceNumber: (back ?? r.objectOrAbsent('settles')).textOrAbsent('invoice_number') ?? '',
      takenBack: back != null,
    );
  }
}

/// A finalized counter receipt, read from its frozen version-1 document.
class CounterReceiptDocument {
  const CounterReceiptDocument({
    required this.number,
    required this.currency,
    required this.priceBasis,
    required this.issuedAt,
    required this.lines,
    required this.totals,
    required this.taxBreakdown,
    required this.operation,
    this.corrects,
    this.note = '',
    this.customerId,
    this.tse,
    this.paid = const [],
    this.sellerId,
    this.invoicePayment,
  });

  /// The one version this reader reads.
  static const readableVersion = 1;

  final String number;
  final String currency;

  /// `gross` or `net`: how the unit prices were read.
  final String priceBasis;

  /// When the receipt was numbered; null when the document does not say.
  final DateTime? issuedAt;
  final List<CounterReceiptLine> lines;
  final TillTotals totals;
  final List<CounterReceiptTax> taxBreakdown;
  final CounterReceiptOperation operation;

  /// Set on a correction: the original it cites.
  final CounterReceiptCorrects? corrects;

  bool get isCorrection => corrects != null;

  /// #4583 -- the customer's note the sale was made with, kept on the receipt beside its document; empty for none.
  final String note;

  /// #4583 -- the member the sale was made to (the document's `financial_subject_id`); null for a sale to nobody named.
  final String? customerId;

  /// #4369 -- what the TSE signed for a German sale, or its outage; null where no TSE signs.
  final CounterReceiptTse? tse;

  /// #4873 -- how the receipt was paid: its accepted tenders as the server keeps them (#4971: a cash tender with the cash
  /// given and the change), in their order. Read beside the frozen document, which does not hold them.
  final List<CounterBookTender> paid;

  /// #4873 -- the member who made the sale (the receipt's `finalized_by_member_id`); null where it is not known.
  final String? sellerId;

  /// Set on a payment of an invoice taken at the till, and on the receipt that gives one back.
  final CounterReceiptInvoicePayment? invoicePayment;

  /// Below zero for money given back. The server stores what a payment gives back above zero: the minus is taken here, once.
  int get direction => (invoicePayment?.takenBack ?? false) ? -1 : 1;

  /// Reads [frozen]: version 1, or [CounterReceiptUnreadable]. Keys a later version adds are not read. [note] is the
  /// customer's note the receipt keeps beside its document.
  factory CounterReceiptDocument.decode(Object? frozen, {String note = '', List<CounterBookTender> paid = const [], String? sellerId}) {
    if (frozen is! Map) throw const CounterReceiptUnreadable('document');
    final r = JsonReader.of(frozen, context: 'counter_receipt');
    final version = r.raw('version');
    if (version != readableVersion) throw CounterReceiptUnreadable('version $version');
    final currency = r.textOrAbsent('currency') ?? '';
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) throw const CounterReceiptUnreadable('currency');
    final payment = CounterReceiptInvoicePayment._read(r);
    // a payment of an invoice sells nothing: it has a total, and neither lines nor tax
    final lines = payment == null ? r.raw('lines') : const <Object?>[];
    if (lines is! List) throw const CounterReceiptUnreadable('lines');
    final totals = r.objectOrNull('totals');
    if (totals == null) throw const CounterReceiptUnreadable('totals');
    final corrects = r.objectOrNull('corrects');
    final paidMinor = payment == null ? 0 : (payment.takenBack ? -1 : 1) * _minor(totals, 'total_minor');
    return CounterReceiptDocument(
      number: r.textOrAbsent('number') ?? '',
      currency: currency,
      priceBasis: r.textOrAbsent('price_basis') ?? 'gross',
      issuedAt: DateTime.tryParse(r.textOrAbsent('issued_at') ?? ''),
      lines: [for (final l in lines) CounterReceiptLine._read(l)],
      totals: TillTotals(
        netMinor: payment == null ? _minor(totals, 'net_minor') : paidMinor,
        taxMinor: _minor(totals, 'tax_minor'),
        grossMinor: payment == null ? _minor(totals, 'gross_minor') : paidMinor,
        currency: currency,
      ),
      taxBreakdown: [for (final t in r.listOrAbsent('tax_breakdown')) CounterReceiptTax._read(t)],
      operation: CounterReceiptOperation._read(r.objectOrAbsent('operation')),
      corrects: corrects == null
          ? null
          : CounterReceiptCorrects(
              receiptId: corrects.textOrAbsent('receipt_id') ?? '',
              number: corrects.textOrAbsent('number') ?? '',
              reason: corrects.textOrAbsent('reason') ?? '',
            ),
      note: note,
      customerId: r.textOrAbsent('financial_subject_id'),
      tse: CounterReceiptTse.read(r.objectOrAbsent('tse').json),
      paid: [...paid.where((t) => t.settles)]..sort((a, b) => a.part.compareTo(b.part)),
      sellerId: sellerId,
      invoicePayment: payment,
    );
  }

  /// What does not agree in the document: the lines against the totals, the tax breakdown against the totals, net
  /// plus tax against gross. Empty for a sound document; the screen shows a document that disagrees as such.
  List<String> get disagreements {
    int sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);
    return [
      if (totals.netMinor + totals.taxMinor != totals.grossMinor) 'totals',
      if (invoicePayment == null && sum(lines.map((l) => l.grossMinor)) != totals.grossMinor) 'lines_gross',
      if (sum(lines.map((l) => l.taxMinor)) != totals.taxMinor) 'lines_tax',
      for (var i = 0; i < lines.length; i++)
        if (lines[i].netMinor + lines[i].taxMinor != lines[i].grossMinor) 'line_${i + 1}',
      if (taxBreakdown.isNotEmpty && sum(taxBreakdown.map((t) => t.grossMinor)) != totals.grossMinor) 'breakdown_gross',
      if (taxBreakdown.isNotEmpty && sum(taxBreakdown.map((t) => t.taxMinor)) != totals.taxMinor) 'breakdown_tax',
    ];
  }
}

/// #4418 -- whether a receipt's document channel (`counter.document_channel`: `share`, `print` or `both`) prints it too.
bool counterChannelPrints(String channel) => channel != _shareOnly;
const _shareOnly = 'share';
