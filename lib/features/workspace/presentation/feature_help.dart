// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4350 -- the features whose row on the Features screen carries a help symbol: the guide section that
// says what switching the feature on adds and where its pages are afterwards.
import '../../../core/help/help_anchors.dart';
import '../domain/workspace_feature.dart';

/// Feature -> the guide section its row opens.
const Map<WorkspaceFeature, String> featureHelpAnchors = {
  // the goods ledger: the Stock menu, with its items, places, deliveries and moves
  WorkspaceFeature.stockManagement: MoneyHelpAnchor.moneyStock,
  // the customers' codes: where they are kept, what finds them and which papers name them
  WorkspaceFeature.customerItemCodes: MoneyHelpAnchor.moneyCustomerCodes,
  // what an item is made of: the card on its page, its form and what "enough for" counts
  WorkspaceFeature.stockRecipes: MoneyHelpAnchor.moneyStockComposition,
};
