// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the places are narrowed by: the level, the kind of place, the member and the state of a booking.
import '../../core/l10n/customer_name_text.dart';
import '../../core/text/collation.dart';
import '../../core/ui/board/board_filters.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/domain/seat.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/widgets/my_reservations_layout.dart' show myReservationStatusWords;
import '../../features/reservations/presentation/widgets/resource_row_info.dart' show deskKindWords;
import '../../l10n/app_localizations.dart';
import '../desk_calendar/desk_calendar.dart' show DeskFilter;

/// The choices of [filter]; [members] are the names by member id.
List<BoardFilterChoice<DeskFilter>> placeChoices(
  AppLocalizations l10n,
  DeskFilter filter, {
  required List<Level> levels,
  required Map<String, String> members,
}) {
  final byName = members.entries.toList()..sort((a, b) => compareNames(a.value, b.value));
  return [
    BoardFilterChoice(
      'level',
      l10n.calendarDeskFilterLevel,
      levelLabels(levels),
      chosen: filter.levelId,
      choose: filter.withLevel,
    ),
    BoardFilterChoice(
      'kind',
      l10n.calendarDeskFilterKind,
      {for (final kind in ResourceKind.values) kind.name: deskKindWords(l10n, kind)},
      chosen: filter.kind?.name,
      choose: (name) => filter.withKind(ResourceKind.values.asNameMap()[name]),
    ),
    BoardFilterChoice(
      'member',
      l10n.calendarDeskColumnMember,
      {for (final MapEntry(:key, :value) in byName) key: customerNameText(l10n, value)},
      chosen: filter.memberId,
      choose: filter.withMember,
    ),
    BoardFilterChoice(
      'state',
      l10n.calendarDeskColumnState,
      {for (final status in ReservationStatus.values) status.name: myReservationStatusWords(l10n, status)},
      chosen: filter.status?.name,
      choose: (name) => filter.withStatus(ReservationStatus.values.asNameMap()[name]),
    ),
  ];
}
