// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the repository of a business's session products, the list their editor reads and what it does.
// The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../application/session_product_commands.dart';
import '../data/supabase_session_products.dart';
import '../domain/session_products.dart';

export '../data/in_memory_session_products.dart' show InMemorySessionProducts;
export '../domain/session_products.dart' show SessionProduct, SessionProductKind, SessionQuotaPeriod;

/// The repository of the products. The Demo overrides it.
final sessionProductRepositoryProvider = Provider<SessionProductRepository>(
  (ref) => SupabaseSessionProducts(ref.watch(selectedWorkspaceClientProvider)),
);

/// The products of [workspaceId], archived ones included, by name.
final sessionProductsProvider =
    FutureProvider.family<List<SessionProduct>, String>(
      (ref, workspaceId) =>
          ref.watch(sessionProductRepositoryProvider).products(workspaceId),
      name: 'sessionProductsProvider',
    );

/// What the products editor does.
final sessionProductCommandsProvider = Provider<SessionProductCommands>(
  (ref) => SessionProductCommands(ref.watch(sessionProductRepositoryProvider)),
);
