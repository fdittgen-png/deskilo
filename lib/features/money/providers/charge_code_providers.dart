// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charge codes of a business, for the block of the delivery charges on a quote or an order.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/charge_code_commands.dart';
import '../data/supabase_charge_code_repository.dart';
import '../domain/charge_code.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_charge_code_repository.dart';

/// Where the charge codes are read and written.
final chargeCodeRepositoryProvider = Provider<ChargeCodeRepository>(
  (ref) => SupabaseChargeCodeRepository(ref.watch(moneyClientProvider)),
);

/// The codes of the business. No silent retry: without them the block offers nothing to add.
final chargeCodesProvider = FutureProvider.autoDispose.family<List<ChargeCode>, String>(
  (ref, workspaceId) => ref.watch(chargeCodeRepositoryProvider).list(workspaceId),
  retry: (_, _) => null,
  name: 'chargeCodesProvider',
);

/// What a person does to the charge codes.
final chargeCodeCommandsProvider = Provider<ChargeCodeCommands>(
  (ref) => ChargeCodeCommands(ref.watch(chargeCodeRepositoryProvider)),
);
