// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places the form that rents one out offers. The app reads them off the plan, the sites and the rate cards and puts
// them here.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/rent_out_places.dart';

/// What the business can rent out, and what of it has a price; a failed read where the app gave none, never an empty list.
final rentOutPlacesProvider = FutureProvider.autoDispose.family<RentOutPlaces, String>(
  (ref, workspaceId) => throw UnimplementedError('the app gives the places to rent out'),
  retry: (_, _) => null,
  name: 'rentOutPlacesProvider',
);
