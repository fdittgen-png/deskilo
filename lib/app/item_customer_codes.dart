// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes on the page of an article: the stock shows them without knowing the customers.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/presentation/customer_codes/customer_codes_section.dart';
import '../features/money/providers/customer_item_code_providers.dart' show customerCodesReadableProvider;
import '../features/stock/providers/item_customer_codes_provider.dart';

/// Hands the card to the stock where the person may see the codes.
final Override itemCustomerCodesFromApp = itemCustomerCodesProvider.overrideWith((ref) {
  if (!ref.watch(customerCodesReadableProvider)) return null;
  return ({required workspaceId, required itemId}) => CustomerCodesSection(
    owner: (workspaceId: workspaceId, customerId: null, itemId: itemId),
    titled: false,
  );
});
