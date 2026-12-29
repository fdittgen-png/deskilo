// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2357 — a filed VAT period is LOCKED (ADR 0039). What its tax points
// amount to may still change after the filing — an invoice voided, a
// payment recorded late with an earlier date — but the filed return
// never does: the difference is declared as a CORRECTION in the next
// return, naming the return it corrects (FR CA3 lines 15/21, DE § 17
// UStG in the period of the change, UK error correction on the next
// return).
//
// The SQL twin is `vat_return_lines` (0406): the return of a period is
// its own tax points that no filed return of another period covers,
// then, for every filed period that ended before it, what those tax
// points amount to now minus what the filed returns declared for them
// (`vat_return_entries`, written by each filing — including the
// corrections it carried, so a change is corrected once).
// `vat_return_parity_test.dart` pins both to one fixture.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import 'vat_input_amounts.dart';

export 'vat_input_amounts.dart' show VatInputAmount;

/// The direction of tax collected on a sale or owed on an acquisition.
const _output = 'output';

/// The direction of tax the business deducts.
const _input = 'input';

/// One document's tax in one direction, at one tax point, rate and category: what a correction compares.
typedef _TaxKey = (String direction, String id, DateTime on, double percent, String category);

/// A filed return's period: the tax points inside it are locked.
class VatPeriodLock {
  const VatPeriodLock({
    required this.declarationId,
    required this.start,
    required this.end,
    required this.filedAt,
  });

  final String declarationId;
  final DateTime start;
  final DateTime end;
  final DateTime filedAt;

  /// Whether [day] lies in the locked period, both ends inclusive.
  bool covers(DateTime day) => !day.isBefore(start) && !day.isAfter(end);

  bool _is(DateTime from, DateTime to) => start == from && end == to;
}

/// One amount a filed return declared for one document at one tax point
/// and rate (a `vat_return_entries` row).
class VatDeclaredAmount {
  const VatDeclaredAmount({
    required this.invoiceId,
    required this.on,
    required this.percent,
    required this.grossCents,
    required this.netCents,
    this.direction = _output,
    this.category = '',
  });

  final String invoiceId;

  /// 'output' for tax collected or owed, 'input' for tax deducted, and what kind of input or acquisition it is.
  final String direction;
  final String category;
  final DateTime on;
  final double percent;
  final int grossCents;
  final int netCents;
}

/// How the id of an amount begins that a till sold on one day; the day follows it, never the id of a receipt.
const vatTillDocument = 'till:';

/// One amount of a return: the period's own, or a correction of the
/// filed return [corrects] names.
class VatReturnAmount {
  const VatReturnAmount({
    required this.invoiceId,
    required this.on,
    required this.percent,
    required this.grossCents,
    required this.netCents,
    this.corrects = '',
    this.direction = _output,
    this.category = '',
  });

  final String invoiceId;

  /// 'output' for tax collected or owed, 'input' for tax deducted, and what kind of input or acquisition it is.
  final String direction;
  final String category;

  /// The tax point; a correction keeps the one in the filed period.
  final DateTime on;
  final double percent;
  final int grossCents;
  final int netCents;
  final String corrects;

  int get vatCents => grossCents - netCents;
  bool get isCorrection => corrects.isNotEmpty;

  /// Whether it is what a till sold on a day, which is no document of the return.
  bool get isTill => invoiceId.startsWith(vatTillDocument);
}

/// The amounts the return of [start]..[end] declares, given the whole
/// [ledger] (`vatTaxPointLedger`), the deductible and acquisition tax of the
/// purchases ([input]), the [locks] of the filed returns and
/// what they [declared].
List<VatReturnAmount> vatReturnAmountsOf(
  Iterable<VatTaxPointAmount> ledger, {
  required DateTime start,
  required DateTime end,
  List<VatPeriodLock> locks = const [],
  List<VatDeclaredAmount> declared = const [],
  Iterable<VatInputAmount> input = const [],
}) {
  final from = DateTime(start.year, start.month, start.day);
  final to = DateTime(end.year, end.month, end.day);
  final earlier =
      [
        for (final l in locks)
          if (l.end.isBefore(from)) l,
      ]..sort((a, b) {
        final byFiling = a.filedAt.compareTo(b.filedAt);
        return byFiling != 0
            ? byFiling
            : a.declarationId.compareTo(b.declarationId);
      });
  bool lockedElsewhere(DateTime day) =>
      locks.any((l) => l.covers(day) && !l._is(from, to));
  VatPeriodLock? correcting(DateTime day) =>
      earlier.where((l) => l.covers(day)).firstOrNull;

  final out = <VatReturnAmount>[];
  final delta = <_TaxKey, (int, int)>{};
  void add(_TaxKey key, int gross, int net) {
    final seen = delta[key] ?? (0, 0);
    delta[key] = (seen.$1 + gross, seen.$2 + net);
  }

  void take(_TaxKey key, int gross, int net) {
    final day = key.$3;
    if (!day.isBefore(from) && !day.isAfter(to) && !lockedElsewhere(day)) {
      out.add(_returned(key, gross, net));
    }
    if (correcting(day) != null) add(key, gross, net);
  }

  for (final a in ledger) {
    take((_output, a.invoiceId, a.on, a.percent, a.returnCategory), a.grossCents, a.netCents);
  }
  for (final i in input) {
    final direction = i.acquisition ? _output : _input;
    take((direction, i.documentId, i.on, i.percent, i.category), i.grossCents, i.netCents);
  }
  for (final d in declared) {
    if (correcting(d.on) != null) {
      add((d.direction, d.invoiceId, d.on, d.percent, d.category), -d.grossCents, -d.netCents);
    }
  }
  for (final MapEntry(key: k, value: v) in delta.entries) {
    if (v.$1 == 0 && v.$2 == 0) continue;
    out.add(_returned(k, v.$1, v.$2, corrects: correcting(k.$3)!.declarationId));
  }
  return out;
}

/// The amount [gross] and [net] of [key] in a return, correcting [corrects].
VatReturnAmount _returned(_TaxKey key, int gross, int net, {String corrects = ''}) => VatReturnAmount(
  direction: key.$1,
  invoiceId: key.$2,
  on: key.$3,
  percent: key.$4,
  category: key.$5,
  grossCents: gross,
  netCents: net,
  corrects: corrects,
);

/// What filing a return of [amounts] records: one entry per document,
/// tax point and rate, the corrections included.
List<VatDeclaredAmount> vatDeclaredBy(Iterable<VatReturnAmount> amounts) {
  final sums = <_TaxKey, (int, int)>{};
  for (final a in amounts) {
    final key = (a.direction, a.invoiceId, a.on, a.percent, a.category);
    final seen = sums[key] ?? (0, 0);
    sums[key] = (seen.$1 + a.grossCents, seen.$2 + a.netCents);
  }
  return [
    for (final MapEntry(key: k, value: v) in sums.entries)
      VatDeclaredAmount(
        direction: k.$1,
        invoiceId: k.$2,
        on: k.$3,
        percent: k.$4,
        category: k.$5,
        grossCents: v.$1,
        netCents: v.$2,
      ),
  ];
}

/// The locks of the filed returns among [declarations].
List<VatPeriodLock> vatPeriodLocksOf(Iterable<VatDeclaration> declarations) => [
  for (final d in declarations)
    if (d.isFiled)
      VatPeriodLock(
        declarationId: d.id,
        start: d.periodStart,
        end: d.periodEnd,
        filedAt: d.submittedAt ?? d.createdAt,
      ),
];

/// The lines a return of [amounts] stores, as `vat_return_summary` does:
/// the period's own per rate, then the corrections per corrected return
/// (found in [declarations]) and rate.
List<VatDeclarationLine> vatReturnLinesOf(
  List<VatReturnAmount> amounts, {
  Iterable<VatDeclaration> declarations = const [],
}) {
  final lines = <VatDeclarationLine>[];
  for (final corrects in {for (final a in amounts) a.corrects}) {
    final corrected = declarations.where((d) => d.id == corrects).firstOrNull;
    final sums = <(String, double, String), List<VatReturnAmount>>{};
    for (final a in amounts) {
      if (a.corrects == corrects) sums.putIfAbsent((a.direction, a.percent, a.category), () => []).add(a);
    }
    // The tax due before the tax deducted, the higher rate first.
    final keys = sums.keys.toList()
      ..sort((a, b) {
        final byDirection = b.$1.compareTo(a.$1);
        if (byDirection != 0) return byDirection;
        final byRate = b.$2.compareTo(a.$2);
        return byRate != 0 ? byRate : a.$3.compareTo(b.$3);
      });
    for (final key in keys) {
      final at = sums[key]!;
      lines.add(
        VatDeclarationLine(
          direction: key.$1,
          percent: key.$2,
          category: key.$3,
          grossCents: at.fold(0, (s, a) => s + a.grossCents),
          netCents: at.fold(0, (s, a) => s + a.netCents),
          vatCents: at.fold(0, (s, a) => s + a.vatCents),
          invoiceCount: {for (final a in at) if (!a.isTill) a.invoiceId}.length,
          tillGrossCents: at.fold(0, (s, a) => a.isTill ? s + a.grossCents : s),
          corrects: corrects,
          correctsStart: corrected?.periodStart,
          correctsEnd: corrected?.periodEnd,
        ),
      );
    }
  }
  return lines;
}

/// The documents a return of [amounts] counts: those of its sales, not the purchases it deducts or taxes itself, nor work on buildings
/// abroad.
Set<String> vatDocumentsOf(Iterable<VatReturnAmount> amounts) => {
  for (final a in amounts)
    if (!a.isTill && a.direction == _output && a.category != VatInputAmount.acquisitionCategory && a.category != vatAbroadCategory) a.invoiceId,
};

/// The totals of a return of [lines]: the net of the sales without work on buildings abroad, and the tax due less the tax deducted.
({int netCents, int vatCents}) vatReturnTotalsOf(Iterable<VatDeclarationLine> lines) => (
  netCents: lines
      .where((l) => l.direction == _output && !l.isAcquisition && !l.isAbroad)
      .fold(0, (sum, l) => sum + l.netCents),
  vatCents: lines.fold(0, (sum, l) => sum + (l.direction == _output ? l.vatCents : -l.vatCents)),
);
