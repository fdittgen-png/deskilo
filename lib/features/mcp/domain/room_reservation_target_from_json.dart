// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The room an assistant asks to reserve, as the server describes it to the person who confirms it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// What a reserved room is for, as the assistant's operation accepts it.
enum RoomAskedFor {
  /// The sessions the person gives for the business.
  business('business'),

  /// Work of the person's own.
  ownWork('own_work');

  const RoomAskedFor(this.wire);

  /// The purpose as the server writes it.
  final String wire;
}

/// A room, the time it is asked for and what for.
class RoomReservationTarget {
  const RoomReservationTarget._({required this.room, this.starts, this.ends, this.purpose, this.note = '', this.price});

  /// The reservation a confirmation's [target] describes; a field that is missing or unreadable is left out, never thrown.
  factory RoomReservationTarget.fromJson(Map<String, Object?> target) {
    final r = JsonReader.of(target, context: 'room_reservation_target');
    final purpose = r.textOrAbsent('purpose');
    return RoomReservationTarget._(
      room: r.textOrAbsent('room') ?? '',
      starts: DateTime.tryParse(r.textOrAbsent('starts_local') ?? ''),
      ends: DateTime.tryParse(r.textOrAbsent('ends_local') ?? ''),
      purpose: RoomAskedFor.values.where((p) => p.wire == purpose).firstOrNull,
      note: r.textOrAbsent('note') ?? '',
      price: switch ((r.intOrAbsent('price_minor'), r.textOrAbsent('currency'))) {
        (final int minor, final String currency) => (minor: minor, currency: currency),
        _ => null,
      },
    );
  }

  /// The room's name.
  final String room;

  /// The start and the end as the business's wall clock shows them, in no time zone of the phone.
  final DateTime? starts;
  final DateTime? ends;

  /// Null for a purpose this app does not know.
  final RoomAskedFor? purpose;
  final String note;

  /// What the room costs the person, in minor units of the currency; null when it costs nothing.
  final ({int minor, String currency})? price;
}
