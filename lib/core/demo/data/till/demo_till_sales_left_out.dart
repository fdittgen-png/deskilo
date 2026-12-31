// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo counts the sales its own till made, by the server's rule: the business's days,
// the corrections beside the sales,
// an invoice paid at the till left aside.
import 'demo_till_domain.dart';
import 'demo_till_figures.dart';

/// Counts over the receipts of one business's till.
class DemoTillSalesLeftOut implements TillSalesLeftOutReader {
  const DemoTillSalesLeftOut({
    required this.receipts,
    required this.siteOfTill,
    required this.defaultSite,
    required this.dayOf,
    this.leftOut,
  });

  /// The receipts of the business's book.
  final Future<List<CounterBookReceipt>> Function(String workspaceId) receipts;

  /// The site a till stands at; null for a till without one.
  final Future<String?> Function(String workspaceId, String tillId) siteOfTill;

  /// The site that answers for what names no site; null where the business has none.
  final Future<String?> Function() defaultSite;

  /// The business's own day of a moment.
  final DateTime Function(DateTime at) dayOf;

  /// Which receipts are left out; every one where null.
  final bool Function(CounterBookReceipt receipt)? leftOut;

  /// The same count over only the receipts [leftOut] names.
  DemoTillSalesLeftOut where(bool Function(CounterBookReceipt receipt) leftOut) => DemoTillSalesLeftOut(
    receipts: receipts,
    siteOfTill: siteOfTill,
    defaultSite: defaultSite,
    dayOf: dayOf,
    leftOut: leftOut,
  );

  /// Whether [r] is a finished sale or correction this count is about.
  bool _counts(CounterBookReceipt r) =>
      r.finalizedAt != null &&
      r.state == 'finalized' &&
      (r.kind == 'sale' || r.kind == 'correction') &&
      (leftOut?.call(r) ?? true);

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    final all = await receipts(period.workspaceId);
    final byId = {for (final r in all) r.id: r};
    final fallback = await defaultSite();
    final sums = <String, TillSalesLeftOut>{};
    for (final r in all.where(_counts)) {
      final day = dayOf(r.finalizedAt!);
      if (day.isBefore(period.from) || day.isAfter(period.to)) continue;
      if (period.issuerSiteId case final issuer?) {
        final till = r.tillId ?? byId[r.correctsId]?.tillId;
        final site = till == null ? null : await siteOfTill(period.workspaceId, till);
        if ((site ?? fallback ?? issuer) != issuer) continue;
      }
      final sale = r.kind == 'sale';
      final sum = sums[r.currency];
      sums[r.currency] = (
        currency: r.currency,
        sales: (sum?.sales ?? 0) + (sale ? 1 : 0),
        salesMinor: (sum?.salesMinor ?? 0) + (sale ? r.totalMinor : 0),
        corrections: (sum?.corrections ?? 0) + (sale ? 0 : 1),
        correctionsMinor: (sum?.correctionsMinor ?? 0) + (sale ? 0 : r.totalMinor),
      );
    }
    return [for (final c in sums.keys.toList()..sort()) sums[c]!];
  }
}

/// Everything a page of the Demo asks of the till: the returns hold all of it, the books the closed days, the files written
/// from the documents nothing.
class DemoTillSalesCounts implements TillSalesCounts {
  const DemoTillSalesCounts(this._all, this._figures);

  final DemoTillSalesLeftOut _all;
  final DemoTillFigures _figures;

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => const [];

  @override
  TillSalesLeftOutReader get ofBooks => _all.where((r) => !_figures.inBooks(r));

  @override
  TillSalesLeftOutReader get ofDocuments => _all;

  @override
  TillInReturnsReader get inReturns => _DemoTillInReturns(_figures);

  @override
  TillVatDaysReader get byDay => _DemoTillVatDays(_figures);
}

/// The Demo's till day by day.
class _DemoTillVatDays implements TillVatDaysReader {
  const _DemoTillVatDays(this._figures);

  final DemoTillFigures _figures;

  @override
  Future<TillVatDays> read(TillReturnPeriod period) async => _figures.vatDays(period.from, period.to);

  @override
  Future<TillIssued> issued(TillReturnPeriod period) async => _figures.issued(period.from, period.to);

  @override
  Future<List<int>> years(String workspaceId) async =>
      {for (final m in _figures.months) m.year}.toList()..sort((a, b) => b.compareTo(a));
}

/// What the Demo's returns hold of the till.
class _DemoTillInReturns implements TillInReturnsReader {
  const _DemoTillInReturns(this._figures);

  final DemoTillFigures _figures;

  @override
  Future<TillInReturns?> read(TillReturnPeriod period) async => _figures.inReturns(period.from, period.to);

  @override
  Future<List<DateTime>> months(String workspaceId) async => _figures.months;

  /// No return of the Demo was declared without its till.
  @override
  Future<void> takeIn(String declarationId) => throw StateError('no return was declared without the till');
}
