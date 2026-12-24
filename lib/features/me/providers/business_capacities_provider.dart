// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses that know me, read once for the whole page on my personal home, with no workspace selected.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../auth/providers/auth_providers.dart';
import '../domain/business_capacities.dart';
import 'me_providers.dart';
import 'me_read_retry.dart';

part 'business_capacities_provider.g.dart';

/// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
/// A failed read is an error the page names. A saved "Who sees me" choice reads it again (VisibilityEditing).
@Riverpod(retry: meReadRetry)
Future<List<KnowingBusiness>> businessCapacities(Ref ref) async {
  if (ref.watch(authStateProvider).value == null) return const [];
  return ref.watch(meRepositoryProvider).businessCapacities();
}
