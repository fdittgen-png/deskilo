// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fees of a business's payment providers are taxed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/provider_fee_commands.dart';
import '../data/supabase_provider_fees.dart';
import '../domain/provider_fees.dart';
import 'credit_providers.dart';

export '../domain/provider_fees.dart';

/// Where the choices are read and written.
final providerFeeRepositoryProvider = Provider<ProviderFeeRepository>(
  (ref) => SupabaseProviderFeeRepository(ref.watch(moneyClientProvider)),
);

/// Makes the commands of one form that opens: each form gets its own, so that a choice sent again is the same request.
final providerFeeCommandsProvider = Provider<ProviderFeeCommands Function()>((ref) {
  final repository = ref.watch(providerFeeRepositoryProvider);
  return () => ProviderFeeCommands(repository);
});

/// The providers of one business with what was chosen for them.
final providerFeesProvider = FutureProvider.autoDispose.family<ProviderFeeSetup, String>(
  (ref, workspaceId) => ref.watch(providerFeeRepositoryProvider).fetch(workspaceId),
  name: 'providerFeesProvider',
);
