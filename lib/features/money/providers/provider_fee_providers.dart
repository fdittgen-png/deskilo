// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fees of the open business's payment providers are taxed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_provider_fees.dart';
import '../domain/provider_fees.dart';
import 'credit_providers.dart';

export '../domain/provider_fees.dart' show ProviderFeeRepository, ProviderFeeSetup;

/// Where the choices are read and written.
final providerFeeRepositoryProvider = Provider<ProviderFeeRepository>(
  (ref) => SupabaseProviderFeeRepository(ref.watch(moneyClientProvider)),
);

/// The providers of the open business with what was chosen for them; null without an open business.
final providerFeesProvider = FutureProvider.autoDispose<ProviderFeeSetup?>(
  (ref) async {
    final repository = ref.watch(providerFeeRepositoryProvider);
    final workspaceId = await currentWorkspaceId(ref);
    return workspaceId == null ? null : repository.fetch(workspaceId);
  },
  name: 'providerFeesProvider',
);
