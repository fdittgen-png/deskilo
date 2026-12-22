// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who opens the rate cards, said once for the route, the menu and the Master data page: whoever prices the places rented
// out, or whoever prices the rooms practitioners hire. The server asks the same of every price it saves.
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';

/// What renting out a place needs switched on.
const placeRentalFeatures = [
  WorkspaceFeature.placeBooking,
  WorkspaceFeature.spaceRental,
  WorkspaceFeature.billingCustomers,
];

/// Whether someone holding [held] prices the places rented out, where [on] answers the business's features.
bool pricesPlaces(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    placeRentalFeatures.every(on) && held.contains(WorkspacePermission.manageBilling);

/// Whether they price the rooms practitioners hire: the services' right and the finances' together.
bool pricesHiredRooms(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    on(WorkspaceFeature.sessionRoomHire) &&
    held.containsAll(const [WorkspacePermission.manageServices, WorkspacePermission.viewFinances]);
