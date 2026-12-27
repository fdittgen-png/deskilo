// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- the accounting export profiles of the current business, for the DATEV export and for the editor on the Master data page.
// The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/accounting_export_profile_commands.dart';
import '../data/supabase_accounting_export_profile_repository.dart';
import '../domain/accounting_export_profile.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_accounting_export_profile_repository.dart' show InMemoryAccountingExportProfiles;

/// The repository of the profiles. The Demo overrides it.
final accountingExportProfileRepositoryProvider = Provider<AccountingExportProfileRepository>(
  (ref) => SupabaseAccountingExportProfileRepository(ref.watch(moneyClientProvider)),
);

/// Every profile of [workspaceId], active and retired.
final accountingExportProfilesProvider = FutureProvider.autoDispose.family<List<AccountingExportProfile>, String>(
  (ref, workspaceId) => ref.watch(accountingExportProfileRepositoryProvider).profiles(workspaceId),
  retry: (_, _) => null,
  name: 'accountingExportProfilesProvider',
);

/// What the owner does to the profiles.
final accountingExportProfileCommandsProvider = Provider<AccountingExportProfileCommands>(
  (ref) => AccountingExportProfileCommands(ref.watch(accountingExportProfileRepositoryProvider)),
);
