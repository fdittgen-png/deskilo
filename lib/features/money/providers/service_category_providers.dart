// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- the service categories of the current business, for the pickers and for the editor on the Master data page. The Demo
// overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/service_category_commands.dart';
import '../data/supabase_service_category_repository.dart';
import '../domain/service_category.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_service_category_repository.dart' show InMemoryServiceCategories;

/// The repository of the categories. The Demo overrides it.
final serviceCategoryRepositoryProvider = Provider<ServiceCategoryRepository>(
  (ref) => SupabaseServiceCategoryRepository(ref.watch(moneyClientProvider)),
);

/// Every category of [workspaceId], active and retired, in the business's order.
final serviceCategoriesProvider = FutureProvider.autoDispose.family<List<ServiceCategory>, String>(
  (ref, workspaceId) => ref.watch(serviceCategoryRepositoryProvider).categories(workspaceId),
  retry: (_, _) => null,
  name: 'serviceCategoriesProvider',
);

/// What the owner does to the categories.
final serviceCategoryCommandsProvider = Provider<ServiceCategoryCommands>(
  (ref) => ServiceCategoryCommands(ref.watch(serviceCategoryRepositoryProvider)),
);
