// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from a refused rental to the rented rooms, where the floor is marked as rented or own and the lease is recorded.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/money/domain/purchase.dart' show purchaseManagePermission;
import '../../features/money/domain/room_rental.dart' show roomRentalManagePermission;
import '../../features/money/presentation/widgets/rented_rooms_sheet.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// Opens the rented rooms for whoever may change them, where the business uses them; the server asks the same of every
/// change.
final Override openRentedRoomsFromApp = openRentedRoomsProvider.overrideWith((ref) {
  final held = {for (final p in ref.watch(myPermissionsProvider)) p.wireName};
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.externalRooms)) return null;
  if (!held.contains(roomRentalManagePermission)) return null;
  return (context, workspaceId) =>
      showRentedRoomsSheet(context, workspaceId, canMatch: held.contains(purchaseManagePermission));
});
