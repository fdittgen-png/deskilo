// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods to be counted, above the counts: what a paid sale took that the stock did not have, each with its place, its
// receipt, the reason and the way to count it there. Nothing is shown when there is nothing to count.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/purchase_labels.dart' show quantityTextInUnit;
import '../domain/goods_to_count.dart';
import '../providers/goods_to_count_providers.dart';

/// Why the stock could not record it, as a sentence.
@visibleForTesting
String goodsToCountReasonText(AppLocalizations l10n, GoodsToCountReason reason) => switch (reason) {
  GoodsToCountReason.notEnough => l10n.goodsToCountNotEnough,
  GoodsToCountReason.lot => l10n.goodsToCountLot,
  GoodsToCountReason.piece => l10n.goodsToCountPiece,
  GoodsToCountReason.notKept => l10n.goodsToCountNotKept,
  GoodsToCountReason.ledgerOff => l10n.goodsToCountLedgerOff,
  GoodsToCountReason.noPlace => l10n.goodsToCountNoPlaceSet,
  GoodsToCountReason.refused => l10n.goodsToCountRefused,
  GoodsToCountReason.unknown => l10n.counterHangingReasonUnknown,
};

/// The section of the goods to be counted in the business [workspaceId].
class GoodsToCountPanel extends ConsumerWidget {
  const GoodsToCountPanel({super.key, required this.workspaceId, required this.onCount});

  final String workspaceId;

  /// Opens the count of one article at its place; null for a person who may not count.
  final void Function(GoodsToCount goods)? onCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(goodsToCountProvider(workspaceId)).settledRead;
    // #4414 kept: the page shows two lists, and the words name the one that is missing
    if (read.hasError) {
      return InlineBanner(
        key: const ValueKey('goods-to-count-unread'),
        icon: Icons.sync_problem_outlined,
        text: l10n.goodsToCountUnread,
        actionLabel: l10n.commonRetry,
        onAction: () => ref.invalidate(goodsToCountProvider(workspaceId)),
      );
    }
    final goods = read.value;
    if (goods == null || goods.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return KitCard(
      key: const ValueKey('goods-to-count'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.goodsToCountTitle, style: theme.textTheme.titleMedium),
          Text(l10n.goodsToCountHint, style: theme.textTheme.bodySmall),
          for (final g in goods) ...[
            const SizedBox(height: AppSpacing.sm),
            _Goods(goods: g, onCount: onCount),
          ],
        ],
      ),
    );
  }
}

/// One article to be counted: how much, where, on which receipt, why, and its count.
class _Goods extends StatelessWidget {
  const _Goods({required this.goods, required this.onCount});

  final GoodsToCount goods;
  final void Function(GoodsToCount goods)? onCount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final g = goods;
    final quantity = quantityTextInUnit(l10n, format, g.quantity, g.unit);
    final place = g.locationName ?? l10n.goodsToCountNoPlace;
    final soldAt = g.soldAt;
    final count = onCount;
    return Column(
      key: ValueKey('goods-to-count-${g.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text([g.itemName, ?g.lotCode, ?g.piece].join(' · '), style: Theme.of(context).textTheme.titleSmall),
        Text(g.broughtBack ? l10n.goodsToCountBack(quantity, place) : l10n.goodsToCountOut(quantity, place)),
        if (soldAt != null) Text(l10n.goodsToCountReceipt(g.number, format.dateTime(soldAt)), style: small),
        Text(goodsToCountReasonText(l10n, g.reason), style: small),
        // an article no longer kept, or without a place, has nowhere to be counted
        if (count != null && g.locationId != null && g.reason != GoodsToCountReason.notKept)
          OutlinedButton(key: ValueKey('goods-to-count-open-${g.id}'), onPressed: () => count(g), child: Text(l10n.stockCountsOpen)),
      ],
    );
  }
}
