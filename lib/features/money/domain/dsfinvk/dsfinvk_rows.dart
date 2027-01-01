// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- the records of a period as DSFinV-K rows, before they are written in a version's columns. Each record is
// filed under its till's close of its business day (Kassenabschluss): the till's client at the TSE names the till
// (Z_KASSE_ID, else the till's id), the day close its number and time; a record of a day not closed is filed under
// close 0 and counted apart. A day can have a close for each site: a record goes under the one its till session was
// counted in, else under the one of its till's site, else under the one of the whole business. A sale and a correction are receipts (Beleg) of turnover (Umsatz), a correction's
// amounts negative and citing the original; a payment of an invoice is a receipt settling a receivable
// (Forderungsaufloesung) without a VAT split (key 5, not taxable), negative and citing the original where it gives a payment
// back (the server stores it above zero: the minus is taken here, once); cash paid in or out and a refund are transfers
// (AVTransfer), in positive and out negative. The TSE values are taken as the TSE returned them.
import 'package:collection/collection.dart' show IterableExtension;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../counter_receipt_tse.dart';
import 'dsfinvk_period.dart';

/// The DSFinV-K VAT key of a frozen percent: 1 standard (19), 2 reduced (7), 3 and 4 the flat rates (10.7, 5.5),
/// 6 exempt (0); 5, not taxable, is a payment's or a transfer's.
int _vatKey(String percent) => switch (num.tryParse(percent)) {
  19 => 1,
  7 => 2,
  10.7 => 3,
  5.5 => 4,
  0 => 6,
  _ => 7, // a rate the keys do not name: "not determinable"
};

/// The rate of a VAT key, as written in the master data.
const Map<int, ({String rate, String name})> dsfinvkVatKeys = {
  1: (rate: '19.00', name: 'Regelsteuersatz'),
  2: (rate: '7.00', name: 'Ermäßigter Steuersatz'),
  3: (rate: '10.70', name: 'Durchschnittsatz (§ 24 Abs. 1 Nr. 3 UStG)'),
  4: (rate: '5.50', name: 'Durchschnittsatz (§ 24 Abs. 1 Nr. 1 UStG)'),
  5: (rate: '0.00', name: 'Nicht Steuerbar'),
  6: (rate: '0.00', name: 'Umsatzsteuerfrei'),
  7: (rate: '0.00', name: 'UmsatzsteuerNichtErmittelbar'),
};

/// One line of a receipt or transfer; the quantity of a correction is negative.
typedef DsfinvkPos = ({int no, String text, String type, ExactQuantity quantity, String unit, int vatKey, int grossMinor, int netMinor, int taxMinor});

/// The quantity of a payment or a transfer.
final ExactQuantity _one = ExactQuantity.parse('1');

/// A payment of a receipt or transfer: `Bar` or `Unbar`.
typedef DsfinvkPay = ({String type, int amountMinor});

/// A receipt or a transfer as a DSFinV-K row: under which close of which till, with its lines, payments and TSE.
class DsfinvkBon {
  const DsfinvkBon({
    required this.till,
    required this.closeNo,
    required this.closeAt,
    required this.day,
    required this.id,
    required this.number,
    required this.type,
    required this.start,
    required this.end,
    required this.grossMinor,
    required this.lines,
    required this.payments,
    required this.recordedAt,
    this.reference,
    this.tse,
    this.tseId,
  });

  /// Z_KASSE_ID.
  final String till;

  /// The close's number (0 when the day is not closed) and when it was made (null then).
  final String closeNo;
  final DateTime? closeAt;

  /// The business day it was recorded on: what picks its version (#4934).
  final DateTime day;
  final String id;
  final String number;

  /// `Beleg` or `AVTransfer`.
  final String type;
  final DateTime start;
  final DateTime end;
  final int grossMinor;
  final List<DsfinvkPos> lines;
  final List<DsfinvkPay> payments;
  final DateTime recordedAt;

  /// The original of a correction or of a payment given back (its number), or a payment's invoice: `(type, name)`.
  final ({String type, String name})? reference;
  final CounterReceiptTse? tse;

  /// The TSE's place in the period's list (Stamm_TSE), from 1; null without a signature.
  final int? tseId;
}

/// A frozen quantity, negative on a correction ([sign] -1); one where the line froze none.
ExactQuantity _quantity(String text, int sign) {
  final quantity = ExactQuantity.tryParse(text).value ?? _one;
  return sign < 0 ? -quantity : quantity;
}

/// The business day of an instant, on the business's clock [wall].
DateTime _day(DateTime instant, DateTime Function(DateTime) wall) {
  final w = wall(instant);
  return DateTime.utc(w.year, w.month, w.day);
}

DateTime? _tseTime(String iso) => iso.isEmpty ? null : DateTime.tryParse(iso)?.toUtc();

/// What files a record: the business's clock, the closes of each day, the till's client and the TSEs by serial.
class _Filing {
  _Filing(this.p, this.wall)
    : _clientOf = {for (final c in p.clients) c.tillId: c.client},
      _serials = [for (final u in p.units) u.serial];

  final DsfinvkPeriod p;
  final DateTime Function(DateTime) wall;
  final Map<String, String> _clientOf;
  late final Map<DateTime, List<DsfinvkClose>> _closes = p.closes.groupListsBy((c) => c.businessDate);
  final List<String> _serials;

  /// The close of [day] that [under] belongs to; the last one of the day where the server does not say.
  DsfinvkClose? _closeOf(DateTime day, DsfinvkFiledUnder? under) {
    final closes = _closes[day];
    if (closes == null || under == null) return closes?.last;
    return closes.firstWhereOrNull((c) => c.number == under.number) ??
        closes.firstWhereOrNull((c) => c.site == under.site) ??
        closes.firstWhereOrNull((c) => c.site.isEmpty);
  }

  int? _tseId(CounterReceiptTse? tse) => tse == null || tse.tssSerial.isEmpty ? null : _serials.indexOf(tse.tssSerial) + 1;

  /// [head] filed under its till's close of its day.
  DsfinvkBon file(({String tillId, DateTime at, String id, String number, String type, int grossMinor, CounterReceiptTse? tse, DsfinvkFiledUnder? under}) head,
      List<DsfinvkPos> lines, List<DsfinvkPay> payments, {({String type, String name})? reference}) {
    final day = _day(head.at, wall);
    final close = _closeOf(day, head.under);
    final tse = head.tse;
    return DsfinvkBon(
      till: _clientOf[head.tillId] ?? (head.tillId.isEmpty ? '-' : head.tillId),
      closeNo: close == null ? '0' : close.number.replaceAll(RegExp('[^0-9]'), '').replaceFirst(RegExp('^0+(?=.)'), ''),
      closeAt: close?.closedAt,
      day: day,
      id: head.id,
      number: head.number,
      type: head.type,
      start: _tseTime(tse?.timeStart ?? '') ?? head.at,
      end: _tseTime(tse?.timeEnd ?? '') ?? head.at,
      grossMinor: head.grossMinor,
      lines: lines,
      payments: payments,
      recordedAt: head.at,
      reference: reference,
      tse: tse,
      tseId: _tseId(tse),
    );
  }

  /// A sale or a correction (negative), or a payment of an invoice (a receivable settled, not taxable).
  DsfinvkBon receipt(DsfinvkReceipt r) {
    if (r.kind == 'payment') {
      final back = r.corrects.isNotEmpty;
      final paid = back ? -r.totalMinor : r.totalMinor;
      return file((tillId: r.tillId, at: r.at, id: r.id, number: r.number, type: 'Beleg', grossMinor: paid, tse: r.tse, under: r.filedUnder),
          [(no: 1, text: 'Forderungsauflösung', type: 'Forderungsaufloesung', quantity: _one, unit: '', vatKey: 5,
            grossMinor: paid, netMinor: paid, taxMinor: 0)],
          _payments(r.tenders, back ? -1 : 1),
          reference: back ? (type: 'Transaktion', name: r.corrects) : r.invoice.isEmpty ? null : (type: 'ExterneRechnung', name: r.invoice));
    }
    final sign = r.kind == 'correction' ? -1 : 1;
    return file((tillId: r.tillId, at: r.at, id: r.id, number: r.number, type: 'Beleg', grossMinor: sign * r.totalMinor, tse: r.tse, under: r.filedUnder),
        [
          for (final (i, l) in r.lines.indexed)
            (no: i + 1, text: l.label, type: 'Umsatz', quantity: _quantity(l.quantity, sign), unit: l.unit, vatKey: _vatKey(l.vatPercent),
             grossMinor: sign * l.grossMinor, netMinor: sign * l.netMinor, taxMinor: sign * l.taxMinor),
        ],
        _payments(r.tenders, sign),
        reference: r.corrects.isEmpty ? null : (type: 'Transaktion', name: r.corrects));
  }

  /// Cash paid in (positive), paid out or refunded (negative): a transfer, not taxable.
  DsfinvkBon movement(DsfinvkMovement m) {
    final signed = m.kind == 'paid_in' ? m.amountMinor : -m.amountMinor;
    return file((tillId: m.tillId, at: m.at, id: m.id, number: m.id, type: 'AVTransfer', grossMinor: signed, tse: m.tse, under: m.filedUnder),
        [(no: 1, text: m.reason, type: m.kind == 'paid_in' ? 'Einzahlung' : 'Auszahlung', quantity: _one, unit: '', vatKey: 5,
          grossMinor: signed, netMinor: signed, taxMinor: 0)],
        [(type: m.tender == 'cash' ? 'Bar' : 'Unbar', amountMinor: signed)]);
  }
}

/// The rows of [p], in the order they were recorded; [wall] reads an instant on the business's clock.
List<DsfinvkBon> dsfinvkBons(DsfinvkPeriod p, DateTime Function(DateTime) wall) {
  final filing = _Filing(p, wall);
  return [for (final r in p.receipts) filing.receipt(r), for (final m in p.movements) filing.movement(m)]
    ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt) != 0 ? a.recordedAt.compareTo(b.recordedAt) : a.id.compareTo(b.id));
}

List<DsfinvkPay> _payments(List<DsfinvkTender> tenders, int sign) {
  final bar = tenders.where((t) => t.kind == 'cash').fold(0, (s, t) => s + t.amountMinor);
  final unbar = tenders.where((t) => t.kind != 'cash').fold(0, (s, t) => s + t.amountMinor);
  return [
    if (bar != 0) (type: 'Bar', amountMinor: sign * bar),
    if (unbar != 0) (type: 'Unbar', amountMinor: sign * unbar),
  ];
}
