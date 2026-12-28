// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door to what is on sale. The Demo and the tests replace it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_items_on_sale.dart';
import '../domain/items_on_sale.dart';

/// Reads and changes what the selected business has on sale.
final itemsOnSaleProvider = Provider<ItemsOnSale>((ref) => SupabaseItemsOnSale(ref.watch(selectedWorkspaceClientProvider)));
