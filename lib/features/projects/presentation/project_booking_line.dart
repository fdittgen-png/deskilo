// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking of a place on the event that was made of it: how far it is and the way to it, on the event and in the form
// that makes time of the event.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../domain/project.dart';
import '../domain/project_booking.dart';
import '../providers/project_places.dart';
import 'member_time_words.dart';
import 'project_booking_words.dart';

/// How far [booking] is, in words, and for who may see it the way to it.
class ProjectBookingLine extends StatelessWidget {
  const ProjectBookingLine({super.key, required this.booking});

  final ProjectBooking booking;

  @override
  Widget build(BuildContext context) => Wrap(
    key: booking.id == null ? null : ValueKey('project-booking-${booking.id}'),
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.sm,
    children: [
      Text(projectBookingText(context.l10n, booking)),
      ProjectBookingWay(booking: booking),
    ],
  );
}

/// The button that opens [booking]; nothing for a reader who may not see it.
class ProjectBookingWay extends ConsumerWidget {
  const ProjectBookingWay({super.key, required this.booking});

  final ProjectBooking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(projectPlacesProvider), id = booking.id;
    if (places == null || id == null) return const SizedBox.shrink();
    return TextButton(
      key: ValueKey('project-booking-open-$id'),
      onPressed: () => places.open(context, ref, id),
      child: Text(context.l10n.projectsBookingOpen),
    );
  }
}

/// When [event] takes place, by its booking: said and not offered to change, with the way to the booking.
class ProjectBookedTimes extends ConsumerWidget {
  const ProjectBookedTimes({super.key, required this.event, required this.booking});

  final ProjectEntry event;
  final ProjectBooking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          memberTimeLine(l10n, appFormatOf(context), ref.watch(businessCalendarProvider), null, (
            day: event.day,
            at: event.atTime,
            minutes: event.minutes,
          )),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(l10n.projectsBookingTimes),
        ProjectBookingWay(booking: booking),
      ],
    );
  }
}
