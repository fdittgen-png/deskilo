// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5231 — the part of a partly taken window the member may still reserve, as
// the active workspace's booking gate and grid would book it, so what the row
// and the sheet offer is what the Reserve button will take.
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/seat_state_logic.dart';
import '../booking_gate_scope.dart';
import 'seat_tap_features.dart';

/// A free stretch the member may reserve, and how its booking sheet opens.
typedef FreeStretchOffer = ({
  HalfDayWindow window,
  Future<void> Function() reserve,
});

/// [firstBookableStretch] with the active workspace's gate, grid and
/// calendar; [watch] rebuilds the caller when any of them changes.
HalfDayWindow? bookableStretchOf(
  WidgetRef ref,
  SeatInWindow at, {
  bool watch = false,
}) {
  final granularity = (watch
          ? ref.watch(bookingGranularityProvider)
          : ref.read(bookingGranularityProvider))
      .value;
  final calendar = (watch
          ? ref.watch(readyWorkspaceContextProvider)
          : ref.read(readyWorkspaceContextProvider))
      ?.calendar;
  final day = (calendar?.dateOf ?? DateUtils.dateOnly)(at.from);
  final dayBased = BookingGranularity.forSlot(
    at.seat.slotMinutes,
    granularity ?? BookingGranularity.flexible,
  ).isDayBased;
  return firstBookableStretch(
    at,
    gate: bookingGateOf(ref, watch: watch),
    slots: dayBased
        ? [HalfDayWindows.morning(day), HalfDayWindows.afternoon(day)]
        : null,
  );
}

/// The offer for [at] while browsing, opening [openSheet] on the free part;
/// null when there is no partial free time to offer.
FreeStretchOffer? freeStretchOffer(
  WidgetRef ref,
  SeatInWindow at,
  Future<void> Function(HalfDayWindow window) openSheet,
) {
  final free = bookableStretchOf(ref, at);
  return free == null ? null : (window: free, reserve: () => openSheet(free));
}
