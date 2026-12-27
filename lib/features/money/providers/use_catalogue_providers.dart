// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the catalogue of the current business and what a person holds of it. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/till_key_commands.dart';
import '../data/supabase_use_catalogue_repository.dart';
import '../domain/use_catalogue.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_use_catalogue.dart' show InMemoryUseCatalogue, useCatalogueTillItemTaken;
export '../domain/use_catalogue.dart';

/// The catalogue's reads. The Demo overrides it.
final useCatalogueRepositoryProvider = Provider<UseCatalogueRepository>(
  (ref) => SupabaseUseCatalogueRepository(ref.watch(moneyClientProvider)),
);

/// #4718 P4 -- naming the till items that sell the passes.
final tillKeyCommandsProvider = Provider<TillKeyCommands>(
  (ref) => TillKeyCommands(ref.watch(useCatalogueRepositoryProvider)),
);

/// Every entry of [workspaceId]'s catalogue, offered and no longer offered.
final useCatalogueProvider = FutureProvider.autoDispose
    .family<List<CatalogueEntry>, String>(
      (ref, workspaceId) =>
          ref.watch(useCatalogueRepositoryProvider).entries(workspaceId),
      retry: (_, _) => null,
      name: 'useCatalogueProvider',
    );

/// What a person of a business holds of its catalogue.
final heldUsesProvider = FutureProvider.autoDispose
    .family<HeldUses, ({String workspaceId, String memberId})>(
      (ref, key) => ref
          .watch(useCatalogueRepositoryProvider)
          .held(key.workspaceId, key.memberId),
      retry: (_, _) => null,
      name: 'heldUsesProvider',
    );
