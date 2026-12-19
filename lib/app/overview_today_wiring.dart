// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's Today cards and the lines of its "New" menu, given by
// the features that own their data and their sheets. Composed here, where the
// features are, so the workspace imports none of them.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/overview_new_actions.dart';
import '../features/workspace/providers/overview_today_cards.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'create_actions.dart';
import 'overview_today/places_in_use_card.dart';
import 'overview_today/today_bookings_card.dart';

/// Puts the Today cards and the "New" menu in a scope's overrides (main.dart,
/// the demo container, the test helpers).
final List<Override> overviewTodayFromFeatures = [
  overviewTodayCardsProvider.overrideWithValue([
    (workspaceId) => TodayBookingsCard(workspaceId: workspaceId),
    (workspaceId) => PlacesInUseCard(workspaceId: workspaceId),
  ]),
  overviewNewActionsProvider.overrideWithValue(overviewNewActions),
];

/// What the Overview's "New" offers: what the person may create anywhere
/// (createActions), and a new booking where places are booked, on Reserve.
@visibleForTesting
List<NewAction> overviewNewActions(BuildContext context, WidgetRef ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  final books =
      features.contains(WorkspaceFeature.placeBooking) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.makeReservations);
  return [
    if (books)
      NewAction(
        id: 'new-booking',
        label: context.l10n.overviewNewBooking,
        run: (at) => unawaited(at.push(Routes.reserve)),
      ),
    ...createActions(context, ref, appRef: ref),
  ];
}
