// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Under the price of the form for goods: what the item costs, where the app does not know it, and in words what the proposed
// price was worked out from. Shown only to whoever may see the finances, and only where the group has a margin.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/price_proposal.dart';
import 'stock_item_price_draft.dart';

/// The cost, the sentence about the proposal, and "Use the proposal" where another price stands in the field.
class StockItemPriceProposal extends StatelessWidget {
  const StockItemPriceProposal({required this.draft, required this.chargesVat, required this.refresh, super.key});

  final StockItemPriceDraft draft;

  /// Whether the price field holds a price with VAT.
  final bool chargesVat;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final costs = draft.group.setup.costs;
    final proposal = draft.proposal;
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (costs?.error case final error?)
          ReadFailureBanner(
            key: const ValueKey('stock-item-cost-failed'),
            error: error,
            onRetry: () async {
              await costs!.read();
              refresh();
            },
          ),
        if (draft.known == null) ...[
          const FormGap(),
          if (draft.several) Text(l10n.stockItemCostSeveral, key: const ValueKey('stock-item-cost-several'), style: small),
          AppAmountField(
            key: const ValueKey('stock-item-cost'),
            controller: draft.cost,
            label: l10n.stockItemCost,
            currency: draft.currency,
            allowNegative: false,
            helper: chargesVat ? l10n.stockItemCostHelpNet : l10n.stockItemCostHelp,
            onChanged: (_) => refresh(),
          ),
        ],
        if (proposal != null) Text(_from(l10n), key: const ValueKey('stock-item-price-from'), style: small),
        if (proposal != null && draft.differs)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('stock-item-price-use'),
              onPressed: () {
                draft.take();
                refresh();
              },
              child: Text(l10n.stockItemPriceUse(_inWords(proposal))),
            ),
          ),
      ],
    );
  }

  /// [minor] in the currency of the business.
  String _inWords(int minor) => draft.format.moneyIn(draft.currency).formatMinor(minor);

  /// What the proposal was worked out from, in one sentence.
  String _from(AppLocalizations l10n) {
    final cost = _inWords(unitCostMinor(draft.basis!) ?? 0);
    final margin = draft.format.ratePercent(draft.marginBps! / 100);
    final from = chargesVat ? l10n.stockItemPriceFromNet(cost, margin, draft.format.ratePercent(draft.input.vatPercent()!)) : l10n.stockItemPriceFrom(cost, margin);
    final rounded = priceRoundingMinor(draft.rounding, Currencies.minorPerMajor(draft.currency));
    if (rounded == null) return from;
    return priceRoundingIsEnding(draft.rounding) ? l10n.stockItemPriceEnding(from, _inWords(rounded)) : l10n.stockItemPriceRounded(from, _inWords(rounded));
  }
}
