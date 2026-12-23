// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4836 -- who sees the studio's pages in the menu: the business gives classes and appointments, and the person reads
// the rosters or keeps the studio. For that person the classes to book are a page of the studio too, named by what
// they do ("Book a class"), in the menu, the breadcrumb and the page's own bar alike.
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';

/// Whether the studio's group shows for a person with [permissions] in a business with [features] on.
bool studioPagesShown(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) =>
    features.contains(WorkspaceFeature.sessions) &&
    (permissions.contains(WorkspacePermission.viewRoster) ||
        permissions.contains(WorkspacePermission.manageServices));

/// What a business has on for its teachers' fees: they are owed through the supplier bills.
const List<WorkspaceFeature> feePageFeatures = [
  WorkspaceFeature.sessions,
  WorkspaceFeature.sessionFreelanceFees,
  WorkspaceFeature.purchases,
];

/// Whether a person with [permissions] sets fees and confirms their statements: the purchases and the finances are both
/// theirs, as the server asks.
bool mayManageFees(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.managePurchases) &&
    permissions.contains(WorkspacePermission.viewFinances);

/// Whether [permissions] hold a right a business gives its practitioners.
bool mayTeach(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.viewRoster) ||
    permissions.contains(WorkspacePermission.checkInSessions) ||
    permissions.contains(WorkspacePermission.bookOwnAppointments) ||
    permissions.contains(WorkspacePermission.reserveRooms);

/// Whether a person with [permissions] is offered the studio's customers table: who books for any practitioner, or a
/// practitioner who reads rosters, checks people in or books for their own clients. The server decides which customers
/// and which figures each of them reads; this only decides whether the page is offered.
bool mayReadDeskCustomers(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.manageReservations) ||
    permissions.contains(WorkspacePermission.manageServices) ||
    permissions.contains(WorkspacePermission.viewRoster) ||
    permissions.contains(WorkspacePermission.checkInSessions) ||
    permissions.contains(WorkspacePermission.bookOwnAppointments);
