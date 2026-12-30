// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the person's classes in Me's own list, beside their place bookings: the same tabs (upcoming,
// past, cancelled), the same period and the same one business shown alone. A class is upcoming while the person holds or
// waits for a place in it and it has not ended; past once it ended or was attended or missed; cancelled when the
// booking was cancelled. A state this build does not know stays readable in the tab its time gives it, with no
// action. A host of an older release (no such read) is not a failure. Pure Dart.
import 'package:meta/meta.dart';

import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import 'my_sessions.dart';
import 'session_booking.dart' show SessionBookingState;

export '../../../core/data/host_composition.dart' show HostEntry;
export '../../../core/data/host_read.dart' show HostQuery, PersonalSource;

/// The tab of the person's list a class belongs to.
enum MySessionsTab {
  upcoming,
  past,
  cancelled;

  /// The tab [item] belongs to at [now].
  static MySessionsTab of(MySessionItem item, DateTime now) {
    if (item.state == SessionBookingState.cancelled) return cancelled;
    final open = switch (item.state) {
      SessionBookingState.booked ||
      SessionBookingState.held ||
      SessionBookingState.waiting ||
      SessionBookingState.offered ||
      SessionBookingState.unknown => true,
      _ => false,
    };
    return open && item.endsAt.isAfter(now) ? upcoming : past;
  }
}

/// What the person may do with one class of their list.
enum MySessionAct {
  /// Cancel a booked place.
  cancel,

  /// Give up a place waited for or offered.
  giveUp,

  /// Take a place offered.
  take;

  /// The acts [item] offers at [now]: none for a class that ended or a state this build does not know. A booked place
  /// is cancelled until the class begins.
  static List<MySessionAct> of(MySessionItem item, DateTime now) {
    if (!item.endsAt.isAfter(now)) return const [];
    return switch (item.state) {
      SessionBookingState.booked when item.startsAt.isAfter(now) => const [cancel],
      SessionBookingState.waiting => const [giveUp],
      SessionBookingState.offered when (item.offeredUntil?.isAfter(now) ?? false) && item.memberId != null =>
        const [giveUp, take],
      SessionBookingState.offered => const [giveUp],
      _ => const [],
    };
  }
}

/// What one tab shows of the person's classes: of every source or of [source] alone, and there of [workspaceId] alone.
@immutable
class MySessionsSelection {
  MySessionsSelection(
    MySessionsComposition composition, {
    required this.tab,
    required DateTime Function(String businessId) nowOf,
    this.source,
    this.workspaceId,
  }) : slots = List.unmodifiable([
        for (final s in composition.slots)
          if (source == null || s.installationId == source) s,
      ]),
      entries = List.unmodifiable([
        for (final e in composition.visible)
          if ((source == null || e.source == source) &&
              (workspaceId == null || e.item.workspaceId == workspaceId) &&
              MySessionsTab.of(e.item, nowOf(e.item.workspaceId)) == tab)
            e,
      ]);

  final MySessionsTab tab;

  /// The installation shown alone; null for every source.
  final String? source;

  /// The business of [source] shown alone; null for every one.
  final String? workspaceId;

  final List<HostSlot<PersonalSource, MySessionItem, HostCursor>> slots;

  /// The classes of the tab, in the composition's order.
  final List<HostEntry<MySessionItem>> entries;

  /// The hosts whose classes could not be read; a host of an older release, which has no such read, is not one.
  List<HostSlot<PersonalSource, MySessionItem, HostCursor>> get failed => [
    for (final s in slots)
      if (s.state == HostSlotState.failed &&
          !(s.failure is HostReadRefused && (s.failure! as HostReadRefused).failure == HostReadFailure.unsupported))
        s,
  ];

  /// A selected host is still read.
  bool get reading => slots.any((s) => s.state == HostSlotState.reading);

  /// A selected host still has a further page.
  bool get hasMore => slots.any((s) => s.state == HostSlotState.read && s.hasMore);

  /// The host that answered, whose source is [installationId].
  PersonalSource? sourceOf(String installationId) {
    for (final s in slots) {
      if (s.installationId == installationId) return s.source;
    }
    return null;
  }
}
