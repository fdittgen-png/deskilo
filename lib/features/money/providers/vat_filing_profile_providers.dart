// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- the VAT filing profiles of the current business, for the VAT file and for the editor on the Master data page. The Demo
// overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../application/vat_filer_inputs.dart';
import '../application/vat_filing_profile_commands.dart';
import '../data/supabase_vat_filing_profile_repository.dart';
import '../domain/vat_filing_profile.dart';
import 'bank_statement_providers.dart' show currentWorkspaceProvider;
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_vat_filing_profile_repository.dart' show InMemoryVatFilingProfiles;

/// The repository of the profiles. The Demo overrides it.
final vatFilingProfileRepositoryProvider = Provider<VatFilingProfileRepository>(
  (ref) => SupabaseVatFilingProfileRepository(ref.watch(moneyClientProvider)),
);

/// Every row of [workspaceId], active and retired.
final vatFilingProfilesProvider = FutureProvider.autoDispose.family<List<VatFilingProfile>, String>(
  (ref, workspaceId) => ref.watch(vatFilingProfileRepositoryProvider).profiles(workspaceId),
  retry: (_, _) => null,
  name: 'vatFilingProfilesProvider',
);

/// What the owner does to the profiles.
final vatFilingProfileCommandsProvider = Provider<VatFilingProfileCommands>(
  (ref) => VatFilingProfileCommands(ref.watch(vatFilingProfileRepositoryProvider)),
);

/// #4533 -- what a VAT file reads of the profiles while the feature is on, and how it keeps the answers it asked.
final vatFilerSourcesProvider = Provider<VatFilerSources>(
  (ref) => VatFilerSources(
    on: featureOn(ref.watch(enabledFeatureKeysProvider), vatFilingProfilesKey, byDefault: false),
    workspaceId: ref.watch(currentWorkspaceProvider.select((w) => w.value?.id)),
    profiles: (id) => ref.read(vatFilingProfilesProvider(id).future),
    commands: ref.watch(vatFilingProfileCommandsProvider),
    refresh: (id) => ref.invalidate(vatFilingProfilesProvider(id)),
  ),
);
