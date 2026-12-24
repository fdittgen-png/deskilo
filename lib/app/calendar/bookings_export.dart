// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bookings on screen as a table file: the rows and the words of the bookings table, the prices included where the
// person may read them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/files/file_delivery.dart';
import '../../core/files/file_delivery_notice.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/trace/trace_logger.dart';
import '../../features/reservations/domain/booking_price.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/widgets/my_reservations_layout.dart' show myReservationStatusWords;
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../desk_calendar/bookings_csv.dart';
import '../desk_calendar/desk_bookings_table.dart' show bookingPriceText;
import '../desk_calendar/desk_calendar.dart' show bookingTargetId;

/// Hands out [bookings], those of [days]; [names] says whose each is and where, [period] which prices to ask for.
Future<void> exportBookings(
  BuildContext context,
  WidgetRef ref,
  List<Reservation> bookings, {
  required DayRange days,
  required BookingPricePeriod? period,
  required ({Map<String, String> members, Map<String, String> places}) names,
}) async {
  final l10n = context.l10n, format = appFormatOf(context);
  final workspace = ref.read(currentWorkspaceProvider).value?.name ?? '';
  var prices = const <String, BookingPrice>{};
  if (period != null) {
    try {
      prices = await ref.read(bookingPricesProvider(period).future);
    } on Object catch (error, stack) {
      // refused or failed, the prices are blank in the file
      TraceLogger.instance.warn('calendar', 'bookings export: prices not read', error: error, stackTrace: stack);
    }
    if (!context.mounted) return;
  }
  final bytes = bookingsCsv(
    bookings,
    header: (
      member: l10n.calendarDeskColumnMember,
      place: l10n.calendarDeskColumnPlace,
      from: l10n.calendarDeskColumnFrom,
      to: l10n.calendarDeskColumnTo,
      state: l10n.calendarDeskColumnState,
      price: l10n.calendarDeskColumnPrice,
    ),
    cells: (
      who: (booking) => names.members[booking.memberId] ?? '',
      place: (booking) => names.places[bookingTargetId(booking)] ?? booking.spaceLabel ?? '',
      at: (instant) => instant.toUtc().toIso8601String(),
      state: (status) => myReservationStatusWords(l10n, status),
      price: (booking) => switch (prices[booking.id]) {
        final price? => bookingPriceText(l10n, (code, minor) => format.moneyIn(code).formatMinor(minor), price),
        null => '',
      },
    ),
  );
  final delivery = await deliverFile(
    context,
    ref,
    bytes: bytes,
    fileName: bookingsCsvName(workspace, days.first.iso, days.last.iso),
  );
  if (!context.mounted) return;
  announceFileDelivery(
    context,
    delivery,
    retry: () => exportBookings(context, ref, bookings, days: days, period: period, names: names),
  );
}
