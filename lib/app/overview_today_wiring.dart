// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's Today cards, given by the features that own their
// data. Composed here, where the features are, so the workspace imports none
// of them.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/workspace/providers/overview_today_cards.dart';
import 'overview_today/places_in_use_card.dart';
import 'overview_today/today_bookings_card.dart';

/// Puts the Today cards in a scope's overrides (main.dart, the demo container,
/// the test helpers).
final List<Override> overviewTodayFromFeatures = [
  overviewTodayCardsProvider.overrideWithValue([
    (workspaceId) => TodayBookingsCard(workspaceId: workspaceId),
    (workspaceId) => PlacesInUseCard(workspaceId: workspaceId),
  ]),
];
