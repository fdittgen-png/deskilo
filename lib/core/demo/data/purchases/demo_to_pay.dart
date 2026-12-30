// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two lists of what the Demo's space owes for its purchases, from the same payables its other pages read.
import '../../../../features/money/domain/purchase.dart';
import '../../../../features/money/domain/to_pay.dart';

/// Answers the open and the paid list as the server does: the same order, the same pages, the same totals.
mixin DemoToPay implements PurchaseRepository {
  static const _pageSize = 50;

  /// The Demo keeps no moment of making: its rows stand in the order of their ids.
  static const _made = '2000-01-01T00:00:00Z';

  @override
  Future<ToPayPage> fetchToPay(String workspaceId, ToPayQuestion question, {ToPayCursor? after}) async {
    final paid = question.list == ToPayList.paid;
    final rows = [
      for (final r in await fetchPayables(workspaceId, kind: question.kind))
        if (_belongs(r.obligation, question))
          PayableRow(obligation: r.obligation, purchase: r.purchase, paidOn: paid ? _settledOn(r.obligation) : null),
    ]..sort((a, b) => _order(_place(a, paid), _place(b, paid), paid));
    final rest = after == null
        ? rows
        : rows.where((r) => _order(_place(r, paid), (DateTime.tryParse(after.day ?? ''), after.id), paid) > 0).toList();
    final shown = rest.take(_pageSize).toList();
    return ToPayPage(
      rows: shown,
      next: rest.length > shown.length
          ? (day: _place(shown.last, paid).$1?.toIso8601String(), created: _made, id: shown.last.obligation.id)
          : null,
      totals: paid ? const [] : _totals(rows),
    );
  }

  /// Whether [o] stands on the list [question] names, and is owed to whom it names.
  static bool _belongs(PurchaseObligation o, ToPayQuestion question) =>
      (question.kind == null || o.creditorKind == question.kind) &&
      o.state != ObligationState.cancelled &&
      (o.remainingCents == 0) == (question.list == ToPayList.paid) &&
      (question.supplierId == null || o.creditorId == question.supplierId);

  /// What [r] is sorted by: the day of payment when it is [paid], else the due date, then its id.
  static (DateTime?, String) _place(PayableRow r, bool paid) => (paid ? r.paidOn : r.obligation.dueOn, r.obligation.id);

  /// The oldest first, the newest first when [paid]; what has no day comes last either way.
  static int _order((DateTime?, String) a, (DateTime?, String) b, bool paid) {
    final sign = paid ? -1 : 1;
    final byDay = switch ((a.$1, b.$1)) {
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
      (final x?, final y?) => sign * x.compareTo(y),
    };
    return byDay != 0 ? byDay : sign * a.$2.compareTo(b.$2);
  }

  /// The day the last part that still stands was settled; null when no part has one.
  static DateTime? _settledOn(PurchaseObligation o) => ([
    for (final a in o.allocations)
      if (!a.isReversal && !a.reversed) ?a.paidOn,
  ]..sort()).lastOrNull;

  /// What [open] leaves, each kind of creditor and each currency apart.
  static List<ToPayTotal> _totals(List<PayableRow> open) {
    final sums = <(CreditorKind, String), (int, int, int)>{};
    for (final PayableRow(obligation: o) in open) {
      final key = (o.creditorKind, o.currency);
      final (count, left, held) = sums[key] ?? (0, 0, 0);
      sums[key] = (count + 1, left + o.remainingCents, held + (o.state == ObligationState.held ? o.remainingCents : 0));
    }
    return [
      for (final MapEntry(key: (kind, currency), value: (count, left, held)) in sums.entries)
        ToPayTotal(kind: kind, currency: currency, count: count, remainingCents: left, heldCents: held),
    ];
  }
}
