// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../domain/appointments.dart';
import '../providers/session_booking_providers.dart';

/// Which of their appointments the person is moving: the service, who gives it, and its day and time until now. Nothing
/// until their bookings are read.
class AppointmentMovingLine extends ConsumerWidget {
  const AppointmentMovingLine({
    required this.workspaceId,
    required this.memberId,
    required this.bookingId,
    required this.service,
    super.key,
  });

  final String workspaceId;
  final String memberId;
  final String bookingId;

  /// The service of the appointment, with the practitioners who give it.
  final AppointmentService service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(memberSessionBookingsProvider((workspaceId: workspaceId, memberId: memberId))).settled;
    final booking = bookings?.where((it) => it.id == bookingId).firstOrNull;
    final sessions = booking == null ? null : ref.watch(upcomingSessionsProvider(workspaceId)).settled;
    final session = sessions?.where((it) => it.id == booking!.sessionId).firstOrNull;
    if (session == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final when = businessClockFormatOf(context).datesAndTime(DateShape.weekdayMonthDay, session.startsAt);
    final person = service.practitioners.where((it) => it.id == session.practitionerId).firstOrNull?.name;
    return Text(
      person == null
          ? l10n.appointmentMoving(service.name, when)
          : l10n.appointmentMovingWith(service.name, person, when),
      key: const ValueKey('appointment-moving'),
      style: Theme.of(context).textTheme.titleMedium,
    );
  }
}
