// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4964 -- a supplier bill compared with its order, line by line (purchase_line_match.dart): at the bill's entry
// once an order is picked, and in its detail and approval. Each order line it charges shows what was ordered,
// accepted, billed before and charged now, what is not covered by accepted goods and its net exposure; what is not
// compared says why; the order, its deliveries and its earlier bills are one tap away. Shown only to whoever
// captures or decides purchases: the server reads the orders only for them (RLS, managePurchases or viewFinances).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_bill_match.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_order_providers.dart';
import 'purchase_labels.dart';

/// The comparison of the saved supplier bill [bill]; nothing for another document, nor unless the person captures
/// or decides purchases and the orders are on.
class PurchaseLineMatchSection extends ConsumerWidget {
  const PurchaseLineMatchSection({
    required this.workspaceId,
    required this.bill,
    required this.canCapture,
    required this.canDecide,
    super.key,
  });

  final String workspaceId;
  final PurchaseSummary bill;

  /// The person captures (managePurchases) or decides (approveExpenses) purchases.
  final bool canCapture;
  final bool canDecide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(canCapture || canDecide) || bill.kind != PurchaseKind.bill || !featureOn(ref.watch(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false)) {
      return const SizedBox.shrink();
    }
    final currency = bill.currency;
    final key = (workspaceId: workspaceId, purchaseId: bill.id, currency: currency);
    final read = ref.watch(billMatchProvider(key));
    return switch (read) {
      AsyncData(:final value) => PurchaseLineMatchView(view: value, currency: currency),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        refusal: context.l10n.purchaseMatchReadFailed,
        retryKey: const ValueKey('purchase-match-retry'),
        onRetry: () => ref.invalidate(billMatchProvider(key)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// The comparison of a bill being entered: [proposed] against the order [orderId] in [currency].
class PurchaseBillEntryMatch extends ConsumerWidget {
  const PurchaseBillEntryMatch({
    required this.workspaceId,
    required this.orderId,
    required this.currency,
    required this.proposed,
    this.onTakeAccepted,
    super.key,
  });

  final String workspaceId;
  final String orderId;
  final String currency;

  /// Every line of the bill as entered; empty before the first amount.
  final List<MatchBillLine> proposed;

  /// Puts the accepted quantity of a line the bill charges too much of into the entry; null offers none.
  final ValueChanged<LineComparison>? onTakeAccepted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final of = ref.watch(orderBillsProvider((workspaceId: workspaceId, orderId: orderId))).value;
    final step = ref.watch(purchaseUnitStepProvider(workspaceId)).value;
    if (of == null || proposed.isEmpty) return const SizedBox.shrink();
    final comparison = compareBill(of: of, billCurrency: currency, proposed: proposed, unitStep: step);
    return PurchaseLineMatchView(
      view: BillMatchView(comparison: comparison, of: of),
      currency: currency,
      onTakeAccepted: onTakeAccepted,
    );
  }
}

/// The comparison as read: each compared line, what is not compared, and the evidence.
class PurchaseLineMatchView extends StatelessWidget {
  const PurchaseLineMatchView({required this.view, required this.currency, this.onTakeAccepted, super.key});

  final BillMatchView view;
  final String currency;

  /// Set only while the bill is being entered: a bill that was saved is recorded as it stands on paper.
  final ValueChanged<LineComparison>? onTakeAccepted;

  static String _reason(AppLocalizations l10n, LineMatchSkip why) => switch (why) {
    LineMatchSkip.noOrder => l10n.purchaseMatchSkipNoOrder,
    LineMatchSkip.otherCurrency => l10n.purchaseMatchSkipOtherCurrency,
    LineMatchSkip.advance => l10n.purchaseMatchSkipAdvance,
    LineMatchSkip.notOnOrder => l10n.purchaseMatchSkipNotOnOrder,
    LineMatchSkip.unit => l10n.purchaseMatchSkipUnit,
  };

  /// One compared line: its quantities with the word of their unit, and what differs from the order.
  Widget _line(AppLocalizations l10n, AppFormat format, LineComparison c) {
    final money = format.moneyIn(currency);
    String measured(ExactQuantity x) => purchaseQuantityInUnit(l10n, format, x, c.line.unit);
    final no = c.line.lineNo;
    return ListTile(
      key: ValueKey('purchase-match-line-$no'),
      contentPadding: EdgeInsets.zero,
      title: Text(c.line.text),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.purchaseMatchLine(measured(c.ordered), measured(c.accepted), measured(c.billedBefore), measured(c.proposed))),
          if (!c.unmatched.isZero)
            Text(
              l10n.purchaseMatchUnmatched(measured(c.unmatched), money.formatMinor(c.exposureCents)),
              key: ValueKey('purchase-match-unmatched-$no'),
            ),
          if (c.priceDifferenceCents != 0)
            Text(l10n.purchaseMatchPrice(money.formatMinor(c.priceDifferenceCents)), key: ValueKey('purchase-match-price-$no')),
          if (c.pendingElsewhere case final p? when !p.isZero)
            Text(l10n.purchaseMatchPending(measured(p)), key: ValueKey('purchase-match-pending-$no')),
          // with nothing left to charge there is no quantity to take
          if (onTakeAccepted case final take? when !c.unmatched.isZero && !c.available.isZero)
            TextButton(
              key: ValueKey('purchase-match-take-$no'),
              onPressed: () => take(c),
              child: Text(l10n.purchaseMatchTakeAccepted),
            ),
        ],
      ),
    );
  }

  List<Widget> _evidence(BuildContext context, AppLocalizations l10n) {
    final of = view.of;
    if (of == null) return const [];
    final order = '/money/purchase-orders/order/${of.order.id}';
    final day = appFormatOf(context).dates(DateShape.date);
    Widget link(String key, String text, String to) => TextButton(
      key: ValueKey(key),
      onPressed: () => openRecordFrom(context, to),
      child: Text(text),
    );
    return [
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          link('purchase-match-order', l10n.purchaseMatchOrder(purchaseOrderNumberText(l10n, of.order)), order),
          for (final r in of.receipts) link('purchase-match-delivery-${r.id}', l10n.purchaseMatchDelivery(day.format(r.receivedOn)), order),
          for (final b in view.earlier)
            link(
              'purchase-match-bill-${b.id}',
              b.approved ? l10n.purchaseMatchBillApproved(b.reference) : l10n.purchaseMatchBillPending(b.reference),
              '/money/purchases/doc/${b.id}',
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(currency);
    final c = view.comparison;
    return Column(
      key: const ValueKey('purchase-line-match'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.purchaseMatchTitle, style: Theme.of(context).textTheme.titleSmall),
        if (c.whole case final why?)
          Text(l10n.purchaseMatchWhole(_reason(l10n, why)), key: ValueKey('purchase-match-skip-${why.name}'))
        else ...[
          for (final l in c.lines) _line(l10n, format, l),
          for (final (i, s) in c.notCompared.indexed)
            Text(
              l10n.purchaseMatchNotCompared(s.line.description, _reason(l10n, s.why)),
              key: ValueKey('purchase-match-not-compared-$i-${s.why.name}'),
            ),
          if (c.matches)
            Text(l10n.purchaseMatchOk, key: const ValueKey('purchase-match-ok'))
          else if (c.exposureCents > 0)
            Text(l10n.purchaseMatchExposure(money.formatMinor(c.exposureCents)), key: const ValueKey('purchase-match-exposure')),
          ..._evidence(context, l10n),
        ],
      ],
    );
  }
}
