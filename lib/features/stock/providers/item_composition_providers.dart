// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_item_compositions.dart';
import '../domain/item_composition.dart';

/// What the items of the selected business are made of (the Demo keeps its own in memory).
final itemCompositionsProvider = Provider<ItemCompositions>((ref) => SupabaseItemCompositions(ref.watch(selectedWorkspaceClientProvider)));

/// What one item and its variants are made of, for the item's page.
final itemCompositionListProvider = FutureProvider.autoDispose.family<List<ItemComposition>, ({String workspaceId, String itemId})>(
  (ref, key) => ref.watch(itemCompositionsProvider).compositions(key.workspaceId, key.itemId),
  name: 'itemCompositionListProvider',
  retry: (_, _) => null,
);
