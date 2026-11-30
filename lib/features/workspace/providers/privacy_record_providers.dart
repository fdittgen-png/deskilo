// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- the retention policies and data stores of the current business, for their screens on the Master data page and for the
// policy a retention hold names. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/application/privacy_record_commands.dart';
import '../../profile/data/supabase_privacy_record_repository.dart';
import '../../profile/domain/privacy_records.dart';
import 'operation_context_providers.dart';

export '../../profile/data/in_memory_privacy_record_repository.dart' show InMemoryPrivacyRecords;

/// The repository of the records. The Demo overrides it.
final privacyRecordRepositoryProvider = Provider<PrivacyRecordRepository>(
  (ref) => SupabasePrivacyRecordRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// Every retention policy of [workspaceId], active and retired.
final retentionPoliciesProvider = FutureProvider.autoDispose.family<List<RetentionPolicy>, String>(
  (ref, workspaceId) => ref.watch(privacyRecordRepositoryProvider).policies(workspaceId),
  retry: (_, _) => null,
);

/// Every data store of [workspaceId], active and retired.
final privacyDataStoresProvider = FutureProvider.autoDispose.family<List<PrivacyDataStore>, String>(
  (ref, workspaceId) => ref.watch(privacyRecordRepositoryProvider).stores(workspaceId),
  retry: (_, _) => null,
);

/// What the owner does to the records.
final privacyRecordCommandsProvider = Provider<PrivacyRecordCommands>(
  (ref) => PrivacyRecordCommands(ref.watch(privacyRecordRepositoryProvider)),
);
