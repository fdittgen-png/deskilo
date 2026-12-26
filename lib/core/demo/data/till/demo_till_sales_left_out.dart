// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo counts the sales its own till made, by the server's rule: the business's days,
// the corrections beside the sales,
// an invoice paid at the till left aside.
import '../../../../features/money/domain/counter_book.dart';
import '../../../../features/money/domain/till_sales_left_out.dart';
import '../../../time/workspace_time.dart';

/// Counts over the receipts of one business's till.
class DemoTillSalesLeftOut implements TillSalesLeftOutReader {
  const DemoTillSalesLeftOut({required this.receipts, required this.siteOfTill, required this.defaultSite});

  /// The receipts of the business's book.
  final Future<List<CounterBookReceipt>> Function(String workspaceId) receipts;

  /// The site a till stands at; null for a till without one.
  final Future<String?> Function(String workspaceId, String tillId) siteOfTill;

  /// The site that answers for what names no site; null where the business has none.
  final Future<String?> Function() defaultSite;

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    final all = await receipts(period.workspaceId);
    final byId = {for (final r in all) r.id: r};
    final fallback = await defaultSite();
    final sums = <String, TillSalesLeftOut>{};
    for (final r in all) {
      final at = r.finalizedAt;
      if (at == null || r.state != 'finalized' || (r.kind != 'sale' && r.kind != 'correction')) continue;
      final day = WorkspaceTime.dateOf(at);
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
