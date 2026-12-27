// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one read every field that chooses a place takes its places from. The app fills it from the sites, the floors and
// their plans.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plan_places.dart';

/// The places of the open business; a failed read where the app gave none, never an empty plan.
final planPlacesProvider = FutureProvider.autoDispose<PlanPlaces>(
  (ref) => throw UnimplementedError('the app gives the places of the plan'),
  retry: (_, _) => null,
  name: 'planPlacesProvider',
);
