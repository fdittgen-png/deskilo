// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- the VAT filing profiles of the current business, for the VAT file and for the editor on the Master data page. The Demo
// overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/vat_filing_profile_commands.dart';
import '../data/supabase_vat_filing_profile_repository.dart';
import '../domain/vat_filing_profile.dart';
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
);

/// What the owner does to the profiles.
final vatFilingProfileCommandsProvider = Provider<VatFilingProfileCommands>(
  (ref) => VatFilingProfileCommands(ref.watch(vatFilingProfileRepositoryProvider)),
);
