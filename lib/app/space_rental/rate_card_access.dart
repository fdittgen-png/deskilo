// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who opens the page of rooms and rentals and which of its parts, said once for the route, the menu and the Master data
// page: whoever prices the places rented out, whoever prices the rooms practitioners hire, and whoever keeps the lease or
// the rented floors. The server asks the same of every change.
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';

/// What renting out a place needs switched on: a rent is money, so the pages of money too. The customers for invoices are
/// not among it, since a member rents as well.
const placeRentalFeatures = [
  WorkspaceFeature.moneyTab,
  WorkspaceFeature.placeBooking,
  WorkspaceFeature.spaceRental,
];

/// Whether someone holding [held] prices the places rented out, where [on] answers the business's features.
bool pricesPlaces(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    placeRentalFeatures.every(on) && held.contains(WorkspacePermission.manageBilling);

/// Whether they price the rooms practitioners hire: the services' right and the finances' together.
bool pricesHiredRooms(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    on(WorkspaceFeature.sessionRoomHire) &&
    held.containsAll(const [WorkspacePermission.manageServices, WorkspacePermission.viewFinances]);

/// Whether they keep the lease the business holds as tenant.
bool keepsLease(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    on(WorkspaceFeature.premisesLease) && held.contains(WorkspacePermission.manageLease);

/// Whether they say which floors the business rents, and keep the rooms on them.
bool keepsRentedFloors(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    on(WorkspaceFeature.externalRooms) && held.contains(WorkspacePermission.manageSites);

/// Whether the page has the part of what the business rents out, for them.
bool seesRentedOut(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    pricesPlaces(on, held) || pricesHiredRooms(on, held);

/// Whether the page has the part of what the business rents from others, for them.
bool seesRentedFromOthers(bool Function(WorkspaceFeature) on, Set<WorkspacePermission> held) =>
    keepsLease(on, held) || keepsRentedFloors(on, held);
