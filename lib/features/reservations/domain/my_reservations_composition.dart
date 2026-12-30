// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2553 C2 -- My reservations composed across every host my account names.
// Each host is a slot with its own state (reading, read, failed); one that
// fails or cannot be reached never hides the others. The pages of all
// slots merge by start time, and an item is shown only up to the horizon:
// the last row of every slot that still has more, so a later page of a
// slower host can never land above what is already on screen. Pure Dart.
//
// C3: a composition walks one way (a past period newest first); the tabs
// (Upcoming, Past, Cancelled) and the source filter select from it; a row
// an action changed is replaced in place; a card's times are its
// workspace's wall clock, with the zone named when it is not the device's.
//
// #3634: the slots, the merge and the stale rows are the generic host composition (core/data/host_composition.dart);
// this file names them for bookings and adds the tabs.
//
// C4: the cache identity is (principal, installation, query): a
// composition names the account it was read for, a slot its host, the
// family its query. A host read again keeps what it showed before, marked
// stale, through an outage; a refusal that withdraws it, a host no longer
// named and another account purge it.
import 'package:meta/meta.dart';

import '../../../core/data/host_composition.dart';
import 'my_reservations.dart';
import 'reservation.dart';

/// Where one host's read stands.
typedef MyReservationsSlotState = HostSlotState;

/// One host's part of My reservations.
typedef MyReservationsSlot = HostSlot<MyReservationsSource, MyReservationItem, MyReservationsCursor>;

/// One booking in the composed list, with the host it came from and the zone of its workspace.
typedef MyReservationEntry = HostEntry<MyReservationItem>;

/// Every host's slot of My reservations, in the order the sources were named.
typedef MyReservationsComposition = HostComposition<MyReservationsSource, MyReservationItem, MyReservationsCursor>;

/// One business of mine: the installation that holds its bookings, and its id there.
typedef MyReservationsBusiness = ({String source, String id});

/// The names of the businesses there is something of mine from in [read]: those its rows name themselves and, where a host
/// has more rows than were read, every one that host was named for.
Map<MyReservationsBusiness, String> myReservationsBusinesses<R extends HostRow, C>(
  HostComposition<MyReservationsSource, R, C> read, {
  required String Function(R row) nameOf,
}) => {
  for (final HostSlot(:source, :hasMore) in read.slots)
    if (hasMore && source.labels.length == source.workspaceIds.length)
      for (final (i, id) in source.workspaceIds.indexed) (source: source.installationId, id: id): source.labels[i],
  for (final row in read.visible) (source: row.source, id: row.item.workspaceId): nameOf(row.item),
};

/// #2553 C3 -- the three views of a person's bookings, by their actual
/// status and end.
enum MyReservationsTab {
  /// Reserved or checked in, and not yet ended.
  upcoming,

  /// Ended, completed or released.
  past,

  /// Cancelled.
  cancelled;

  /// The tab [item] belongs to at [now].
  static MyReservationsTab of(MyReservationItem item, DateTime now) {
    if (item.status == ReservationStatus.cancelled) return cancelled;
    final open = item.status == ReservationStatus.reserved ||
        item.status == ReservationStatus.checkedIn;
    return open && item.endsAt.isAfter(now) ? upcoming : past;
  }

  /// The direction its period is read in: the past newest first.
  MyReservationsDirection get direction => this == past
      ? MyReservationsDirection.descending
      : MyReservationsDirection.ascending;
}

/// #2553 C3 -- what one tab shows of a composition, for every business or
/// the one [MyReservationsSelection.business] names.
@immutable
class MyReservationsSelection {
  MyReservationsSelection(
    MyReservationsComposition composition, {
    required this.tab,
    required DateTime Function(String businessId) nowOf,
    this.business,
  })  : slots = List.unmodifiable([
          for (final s in composition.slots)
            if (business == null || s.installationId == business.source) s,
        ]),
        entries = List.unmodifiable([
          for (final e in composition.visible)
            if ((business == null || e.source == business.source && e.item.workspaceId == business.id) &&
                MyReservationsTab.of(e.item, nowOf(e.item.workspaceId)) == tab)
              e,
        ]);

  final MyReservationsTab tab;

  /// The business shown alone; null for all of them.
  final MyReservationsBusiness? business;

  /// The slots the selection reads from.
  final List<MyReservationsSlot> slots;

  /// The bookings of the tab, in the composition's order.
  final List<MyReservationEntry> entries;

  /// One of the selected hosts still has a further page.
  bool get hasMore =>
      slots.any((s) => s.state == MyReservationsSlotState.read && s.hasMore);

  /// Every selected host answered all of its pages and none holds a
  /// booking of this tab: only then is the tab empty.
  bool get empty =>
      entries.isEmpty &&
      slots.every((s) => s.state == MyReservationsSlotState.read && !s.hasMore);
}
