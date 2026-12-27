// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 6 -- what a row of the period's bookings shows: the booking, who booked it, the place's name, and the
// place's kind (a seat, a meeting room, a parking slot, a desk, an office, a level), with a parking slot's kind
// (electric, accessible) as an icon and a word. Read as one: the bookings, the names and the plan's places together,
// so a list never stands with a name or a kind it could not read.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/reservation.dart';
import '../../providers/reservation_providers.dart';
import '../widgets/resource_row_info.dart' show Seat;

/// A booking of the period with what its row names: who booked it, the place's name (null: the plan has no name
/// for it) and, for a seat, room or parking slot, the place itself.
typedef PeriodRow = ({Reservation booking, String member, String? place, Seat? seat});

/// The months [from]..[to] (`YYYY-MM`), narrowed to [level] when given.
typedef PeriodAsk = ({String from, String to, String? level});

/// The bookings of [PeriodAsk] with the names and places their rows show, read as one.
final periodRowsProvider = FutureProvider.autoDispose.family<List<PeriodRow>, PeriodAsk>((ref, ask) async {
  final level = ask.level;
  final namesRead = ref.watch(memberNamesProvider.future);
  final placesRead = ref.watch(bookingTargetNamesProvider.future);
  final seatsRead = ref.watch(periodPlaceSeatsProvider.future);
  final bookings = await ref.watch(
    level == null
        ? periodReservationsProvider(ask.from, ask.to).future
        : levelPeriodReservationsProvider(ask.from, ask.to, level).future,
  );
  final names = await namesRead;
  final places = await placesRead;
  final seats = await seatsRead;
  return [
    for (final r in bookings)
      (
        booking: r,
        member: names[r.memberId] ?? '',
        place: places[r.seatId ?? r.deskId ?? r.officeId ?? r.levelId ?? ''],
        seat: seats[r.seatId],
      ),
  ];
}, name: 'periodRowsProvider');
