// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/domain/seat.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart';

export '../../../plan/domain/seat.dart' show Seat;

/// #2631 — what a Reserve row says about a bookable resource beyond its
/// state: a meeting room, a parking slot (with the electric marker) or a
/// plain seat. Pure presentation helpers over the seat's kind.

/// The icon of a row: the block sign, a room, a parking slot (electric
/// ones with the charging station) or the seat the list always showed.
IconData seatRowIcon(Seat seat, SeatState state) {
  final free = state == SeatState.free;
  if (state == SeatState.blocked) return Icons.block;
  return switch (seat.resourceKind) {
    ResourceKind.room =>
      free ? Icons.meeting_room_outlined : Icons.meeting_room,
    ResourceKind.parking =>
      seat.parkingKind == ParkingKind.ev
          ? (free ? Icons.ev_station_outlined : Icons.ev_station)
          : Icons.local_parking,
    ResourceKind.seat => free ? Icons.event_seat_outlined : Icons.event_seat,
  };
}

/// The word of a place's kind (#4815: also before a place named by a number alone).
String deskKindWords(AppLocalizations l10n, ResourceKind kind) => switch (kind) {
  ResourceKind.seat => l10n.spaceKindSeat,
  ResourceKind.room => l10n.reserveMeetingRoom,
  ResourceKind.parking => l10n.reserveParkingStandard,
};

/// The words a screen reader gets for the electric marker; null elsewhere.
String? seatRowSemantics(AppLocalizations l10n, Seat seat) =>
    seat.parkingKind == ParkingKind.ev ? l10n.reserveEvMarker : null;

/// The two lines under a row's title: where it is (when the seat's name is
/// the title) with what it is, then its state.
String seatRowSubtitle(
  AppLocalizations l10n,
  Seat seat, {
  required String place,
  required String stateText,
}) => [
  [
    if (seat.name.isNotEmpty) place,
    ?resourceLine(l10n, seat),
  ].where((s) => s.isNotEmpty).join(' · '),
  stateText,
].where((s) => s.isNotEmpty).join('\n');

/// The slot a resource is booked in, in words; null when it follows the
/// workspace (every plain seat).
String? _slotLine(AppLocalizations l10n, int? slotMinutes) =>
    switch (slotMinutes) {
      null => null,
      60 => l10n.reserveSlotHour,
      1440 => l10n.reserveSlotDay,
      final m => l10n.reserveSlotMinutes(m),
    };

/// The descriptive line of a room or a parking slot (kind, capacity, slot);
/// null for a plain seat that follows the workspace's slot.
String? resourceLine(AppLocalizations l10n, Seat seat) {
  final kind = switch (seat.resourceKind) {
    ResourceKind.room =>
      seat.capacity == null
          ? l10n.reserveMeetingRoom
          : l10n.reserveRoomFor(seat.capacity!),
    ResourceKind.parking => switch (seat.parkingKind) {
      ParkingKind.ev => l10n.reserveParkingEv,
      ParkingKind.accessible => l10n.reserveParkingAccessible,
      _ => l10n.reserveParkingStandard,
    },
    ResourceKind.seat => null,
  };
  final parts = [kind, _slotLine(l10n, seat.slotMinutes)].nonNulls;
  return parts.isEmpty ? null : parts.join(' · ');
}

/// #4795 slice 6 -- the kind of a booking's place: [id] names its filter chip, [words] say it, and [bay] is a parking
/// slot's own kind (electric, accessible) as an icon and a word.
typedef BookedPlaceKind = ({String id, String words, ({IconData icon, String words})? bay});

/// The kind of the place [booking] books; [seat] is the seat, room or parking slot it books, when the plan has it.
BookedPlaceKind placeKindOf(AppLocalizations l10n, Reservation booking, Seat? seat) {
  if (seat != null) {
    final kind = seat.resourceKind;
    return (
      id: kind.name,
      words: deskKindWords(l10n, kind),
      bay: kind != ResourceKind.parking
          ? null
          : switch (seat.parkingKind) {
              ParkingKind.ev => (icon: Icons.ev_station_outlined, words: l10n.editorParkingEv),
              ParkingKind.accessible => (icon: Icons.accessible, words: l10n.editorParkingAccessible),
              _ => null,
            },
    );
  }
  return switch (booking) {
    Reservation(deskId: _?) => (id: 'desk', words: l10n.spaceKindDesk, bay: null),
    Reservation(officeId: _?) => (id: 'office', words: l10n.spaceKindOffice, bay: null),
    Reservation(levelId: _?) => (id: 'level', words: l10n.spaceKindLevel, bay: null),
    // A seat the plan no longer holds: still a seat.
    _ => (id: ResourceKind.seat.name, words: l10n.spaceKindSeat, bay: null),
  };
}

/// The kind of a place in its cell: the word, and for an electric or accessible parking slot its icon and word. A
/// screen reader reads the kind and the slot's kind as one sentence.
class BookedPlaceKindCell extends StatelessWidget {
  const BookedPlaceKindCell({required this.kind, super.key});

  final BookedPlaceKind kind;

  @override
  Widget build(BuildContext context) {
    final bay = kind.bay;
    return Semantics(
      label: bay == null ? kind.words : '${kind.words}, ${bay.words}',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs,
        children: [
          Text(kind.words),
          if (bay != null) ...[
            Icon(bay.icon, size: Theme.of(context).textTheme.bodyMedium?.fontSize),
            Text(bay.words),
          ],
        ],
      ),
    );
  }
}
