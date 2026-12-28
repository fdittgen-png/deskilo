// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a place may say and offer, for the person looking on: each use only while its function is on and to whoever
// may open the page behind it. A use left out is neither read nor named.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/navigation/place_seams.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/site_figures_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../lease_of_place.dart';
import 'booked_here.dart';
import 'classes_here.dart';
import 'costs_here.dart';
import 'goods_here.dart';
import 'rented_here.dart';
import 'till_here.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// What the person [held] may do while the functions [on] are switched on.
class _Access {
  const _Access(this.on, this.held);

  final Set<WorkspaceFeature> on;
  final Set<WorkspacePermission> held;

  bool has(Set<WorkspaceFeature> functions) => on.containsAll(functions);
  bool any(Set<WorkspacePermission> rights) => held.any(rights.contains);

  bool get calendar => has(const {_F.placeBooking, _F.calendarTab}) && any(const {_P.viewCalendar});

  /// The plan or the calendar shows this person the bookings of others.
  bool get bookings => has(const {_F.placeBooking}) && (any(const {_P.makeReservations}) || calendar);
  bool get classes => has(const {_F.sessions}) && any(const {_P.manageServices});
  bool get rentals => has(const {_F.spaceRental, _F.placeBooking, _F.moneyTab}) && any(const {_P.manageBilling});
  bool get stores => has(const {_F.stockManagement}) && any(const {_P.viewStock, _P.manageStock});
  bool get tills => has(const {_F.counterTillSessions}) && any(const {_P.issueInvoices, _P.viewFinances});
  bool get leases => has(const {_F.premisesLease}) && any(const {_P.viewFinances, _P.manageLease});

  /// The rules are read with the figures and changed with the billing: the page behind the line asks for all three.
  bool get costs => has(const {_F.purchaseAnalytics}) && held.containsAll(const {_P.viewFinances, _P.viewAnalytics, _P.manageBilling});
}

/// Gives the page and the sheet of a place their uses, their forms and what comes next.
final List<Override> placeUsesFromApp = [
  placePagesProvider.overrideWith((ref) => ref.watch(enabledFeaturesSyncProvider).contains(_F.placeBooking)),
  siteFiguresWayProvider.overrideWith((ref) => ref.watch(siteFiguresShownProvider)),
  placeUsesProvider.overrideWith((ref) {
    final may = _Access(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider));
    return {
      if (may.calendar) PlaceUseKind.booked: bookedHere,
      if (may.classes) PlaceUseKind.classes: classesHere,
      if (may.rentals) PlaceUseKind.rentedOut: rentedHere,
      if (may.stores) PlaceUseKind.goods: goodsHere,
      if (may.tills) PlaceUseKind.till: tillHere,
      if (may.leases) PlaceUseKind.lease: leaseHere,
      if (may.costs) PlaceUseKind.costs: costsHere,
    };
  }),
  placeUseAddsProvider.overrideWith((ref) {
    final may = _Access(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider));
    return [
      if (may.classes) addClassesHere,
      if (may.rentals) addRentalHere,
      if (may.stores && may.held.contains(_P.manageStock)) addGoodsHere,
      if (may.leases && may.held.contains(_P.manageLease)) addLeaseHere,
      if (may.costs) addCostsHere,
    ];
  }),
  placeNextSourcesProvider.overrideWith((ref) {
    final may = _Access(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider));
    return [
      if (may.bookings) nextBookingsHere,
      if (may.bookings && may.has(const {_F.sessions})) nextClassesHere,
    ];
  }),
];
