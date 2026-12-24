// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the page of an order makes a purchase draft from the articles chosen on it. The drafts from articles belong to the
// stock, which the composition root wires (the money feature never imports it).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';

/// One line of a purchase draft: [quantity] of an item, in the purchase [unit] of the supplier's article [mappingId].
typedef PurchaseDraftLine = ({
  String itemId,
  String? variantId,
  String itemName,
  String mappingId,
  ExactQuantity quantity,
  String unit,
});

/// The draft that was made, and how many of its lines still need a price.
typedef PurchaseDraftMade = ({String? orderId, String number, int withoutPrice});

/// Makes purchase drafts from the suppliers' articles.
abstract interface class PurchaseDraftMaker {
  /// Makes one draft of [lines] from [supplierId]; nothing is ordered or sent. The same [requestId] answers once.
  Future<PurchaseDraftMade> make(
    String workspaceId, {
    required String supplierId,
    required List<PurchaseDraftLine> lines,
    required String requestId,
  });

  /// Why [make] was refused or failed, in the reader's words.
  String problem(AppLocalizations l10n, Object error);
}

/// Null for whoever may not buy, and where a function the drafts need is off.
final purchaseDraftMakerProvider = Provider<PurchaseDraftMaker?>((ref) => null);
