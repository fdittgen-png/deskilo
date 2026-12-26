// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking takes more of a place while the business books none: what is said then, and the way on once it does again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/reservation.dart';
import '../seat_tap/seat_tap_features.dart';
import 'booking_range_text.dart';

/// Whether [window] takes more of the place than [r] has: it begins earlier or ends later. The server asks for the booking
/// of places then, and for nothing when a booking only gets shorter.
bool takesMoreOfThePlace(Reservation r, HalfDayWindow window) =>
    window.start.isBefore(r.startsAt) || window.end.isAfter(r.endsAt);

/// Whether the business books places, as the page has read it.
bool placesAreBooked(WidgetRef ref) => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking);

/// The question before a booking of a business that books no places gets the longer time [window]: the new time, and the
/// button that saves it, which waits for the function. It answers true when the time may be saved now.
class ReservationLongerTime extends StatelessWidget {
  /// Asks about [window].
  const ReservationLongerTime({super.key, required this.window});

  /// The time that was picked.
  final HalfDayWindow window;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    return SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('reservation-longer-time'),
        padding: AppSpacing.gutterAll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.reservationEditTimes, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              bookingDayAndRangeText(
                context,
                format,
                l10n,
                day: format.dates(DateShape.weekdayMonthDay).format(format.wall(window.start)),
                start: window.start,
                end: window.end,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            NeedsFunction(
              function: NeededFunction.placeBooking,
              align: CrossAxisAlignment.stretch,
              button: (_, {required ready}) => FilledButton(
                key: const ValueKey('reservation-longer-time-save'),
                onPressed: ready ? () => Navigator.of(context).pop(true) : null,
                child: Text(l10n.commonSave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
