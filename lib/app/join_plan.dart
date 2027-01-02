// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan behind a request to join, for whoever accepts it: from the member's row and the prices of the business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/events/providers/event_providers.dart';
import '../features/money/domain/fee_band.dart';
import '../features/money/providers/money_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// What [ask] would be given: the share on the member's row, or for somebody who comes back what the business gives a new
/// member, as the server does once they are let in. Null where the business charges nothing for it.
Future<JoinPlan?> joinPlanOf(Ref ref, JoinAsk ask) async {
  // everything is watched before the first gap
  final repository = ref.watch(workspaceRepositoryProvider);
  final features = ref.watch(enabledFeaturesSyncProvider);
  final workspace = ref.watch(currentWorkspaceProvider.future);
  final members = ref.watch(workspaceMembersProvider.future);
  final bands = ref.watch(feeBandsProvider.future);
  // only a record the business kept can have a price agreed with its person
  final deal = ask.kept && features.contains(WorkspaceFeature.priceNegotiations)
      ? ref.watch(priceNegotiationProvider(ask.memberId).future)
      : null;
  if (!features.contains(WorkspaceFeature.moneyTab)) return null;
  final open = await workspace;
  if (open == null) return null;
  final int? share;
  if (ask.again) {
    final defaults = await repository.fetchNewMemberDefaults(open.id);
    share = defaults.forPlaces(placesOn: features.contains(WorkspaceFeature.placeBooking)).subscriptionPct;
  } else {
    share = (await members).where((m) => m.id == ask.memberId).firstOrNull?.subscriptionPct;
  }
  if (share == null) return null;
  final fee = feeBandFor(await bands, share)?.feeCents ?? 0;
  if (fee == 0) return null;
  return (share: share, monthMinor: (await deal)?.active == null ? fee : null);
}
