// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The purchase drafts an order's page makes, by the stock's command (the money feature never imports the stock).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../features/money/providers/purchase_draft_maker_provider.dart';
import '../features/stock/domain/stock_reorder.dart';
import '../features/stock/presentation/stock_config_text.dart';
import '../features/stock/providers/stock_providers.dart';
import '../l10n/app_localizations.dart';

/// Makes a purchase draft where the stock's own proposals are made.
class StockPurchaseDrafts implements PurchaseDraftMaker {
  const StockPurchaseDrafts(this._ref);

  final Ref _ref;

  @override
  Future<PurchaseDraftMade> make(
    String workspaceId, {
    required String supplierId,
    required List<PurchaseDraftLine> lines,
    required String requestId,
  }) async {
    final draft = await _ref.read(stockReorderProvider).createDraft(
      workspaceId,
      supplierId: supplierId,
      lines: [
        for (final l in lines)
          // the draft is of an order, not of a reorder point at a site
          ReplenishmentLine(
            pointId: '',
            siteCode: '',
            itemId: l.itemId,
            variantId: l.variantId,
            itemName: l.itemName,
            unit: l.unit,
            quantity: l.quantity,
            mappingId: l.mappingId,
          ),
      ],
      requestId: requestId,
    );
    if (_ref.mounted) {
      // the stock's lists tell what stands in drafts
      _ref
        ..invalidate(stockReplenishmentProvider(workspaceId))
        ..invalidate(stockLowProvider(workspaceId));
    }
    return (orderId: draft.orderId, number: draft.number ?? '', withoutPrice: draft.withoutPrice);
  }

  @override
  String problem(AppLocalizations l10n, Object error) => stockProblemText(l10n, error);
}
