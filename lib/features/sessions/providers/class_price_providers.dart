// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the prices of the classes are read, and the prices the booking page shows. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_class_prices.dart';
import '../domain/class_price.dart';
import 'session_resource_providers.dart' show sessionWeeksAheadProvider;

export '../data/in_memory_class_prices.dart' show InMemoryClassPrices;
export '../domain/class_price.dart';

/// Where the prices are read.
final classPricePortProvider = Provider<ClassPricePort>(
  (ref) => SupabaseClassPrices(ref.watch(selectedWorkspaceClientProvider)),
);

/// The prices of the classes of [workspaceId], by session id, for the weeks the booking page lists. A read of its own:
/// the classes are listed and booked while it runs, and when it fails. Kept by business, so the prices of one are never
/// shown on the classes of another.
final classPricesProvider = FutureProvider.autoDispose.family<Map<String, ClassPrice>, String>((ref, workspaceId) async {
  final now = ref.watch(clockProvider).now();
  final port = ref.watch(classPricePortProvider);
  final weeks = await ref.watch(sessionWeeksAheadProvider(workspaceId).future);
  return port.prices(workspaceId, from: now, to: now.add(Duration(days: 7 * weeks)));
}, name: 'classPricesProvider');
