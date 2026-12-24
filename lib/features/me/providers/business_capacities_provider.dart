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
/// A failed read is an error the page names. It is read again when the choices of "Who sees me" have changed.
@Riverpod(retry: meReadRetry)
Future<List<KnowingBusiness>> businessCapacities(Ref ref) async {
  if (ref.watch(authStateProvider).value == null) return const [];
  // Which part reaches which business follows the choices. Their first answer changes nothing here, only a later one
  // that differs: the page opens with one read of this list.
  ref.listen(myVisibilityProvider, (before, now) {
    final known = before?.value;
    if (known != null && now.value != known) ref.invalidateSelf();
  });
  return ref.watch(meRepositoryProvider).businessCapacities();
}
