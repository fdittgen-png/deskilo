// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4521 -- the terms of a supplier's article for an item, read through the stock's one reader. The composition root wires it (the money
// feature never imports the stock); with nothing wired a line starts from nothing.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/supplier_item_terms.dart';

/// One item of one supplier of one business.
typedef SupplierItemKey = ({String workspaceId, String supplierId, String itemId});

/// The active mapping's terms for [SupplierItemKey]; null where the supplier has none, the stock is off, or nothing is wired.
final supplierItemTermsProvider = FutureProvider.autoDispose.family<SupplierItemTerms?, SupplierItemKey>((ref, key) async => null);
