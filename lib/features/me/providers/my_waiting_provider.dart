// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What waits for the person in each of their businesses, as Me shows it: read when Me opens and when the app comes
// back to the front, never on a timer.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart' show personalClientProvider;
import '../../../core/lifecycle/app_foreground.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_my_waiting.dart';
import '../domain/my_waiting.dart';
import 'me_read_retry.dart';

/// Where it is read. The Demo and the tests answer from memory.
final myWaitingPortProvider = Provider<MyWaitingPort>(
  (ref) => SupabaseMyWaiting(ref.watch(personalClientProvider)),
);

/// What waits in each business of the signed-in person; nothing while nobody is signed in.
final myWaitingProvider = FutureProvider.autoDispose<List<BusinessWaiting>>((ref) async {
  if (ref.watch(currentAccountIdProvider) == null) return const [];
  ref.onDispose(onReturnToForeground(ref.invalidateSelf));
  return ref.watch(myWaitingPortProvider).read();
}, retry: meReadRetry, name: 'myWaitingProvider');
