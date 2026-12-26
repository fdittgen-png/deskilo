// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What customers call an article, on the article's page. The codes belong to the customers, whom the stock does not know: the
// composition root hands the card in.
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The card's content for one article of one business.
typedef ItemCustomerCodes = Widget Function({required String workspaceId, required String itemId});

/// Draws the customers' codes of an article; null where the business has none or the person may not see them.
final itemCustomerCodesProvider = Provider<ItemCustomerCodes?>((ref) => null);
