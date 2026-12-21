// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands beside the appointments' grid at the desk: the panel that books an appointment for a client (the picker the
// phone page holds, opened on the practitioner, the day and the time tapped) and the panel of one appointment opened.
// Both read nothing of their own: the picker reads the free times the server computes, the appointment is the one drawn.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/kit/list_detail_scaffold.dart' show ListDetailMetrics;
import '../../features/sessions/domain/appointments.dart';
import '../../features/sessions/domain/session_booking.dart';
import '../../features/sessions/presentation/appointment_picker.dart';

/// The panel beside the grid: a title, a way to close it, and what it holds under them.
class AppointmentDeskPanel extends StatelessWidget {
  const AppointmentDeskPanel({required this.title, required this.onClose, required this.child, super.key});

  final String title;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      key: const ValueKey('appointment-desk-panel'),
      width: ListDetailMetrics.pane,
      child: DecoratedBox(
        decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: theme.colorScheme.outlineVariant))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg, end: AppSpacing.sm, top: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
                  IconButton(
                    key: const ValueKey('appointment-desk-close'),
                    tooltip: context.l10n.commonClose,
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Books an appointment for a client in the panel: the services the caller may book for a client, opened on [start].
class AppointmentDeskBooking extends StatelessWidget {
  const AppointmentDeskBooking({required this.workspaceId, required this.services, required this.start, super.key});

  final String workspaceId;
  final List<AppointmentService> services;
  final AppointmentDeskStart start;

  @override
  Widget build(BuildContext context) =>
      AppointmentPicker(workspaceId: workspaceId, services: services, forClient: true, desk: start);
}

/// One appointment opened beside the grid: its service, its day and hours, who gives it and where; whoever may see the
/// rosters reaches the person booked on its roster, and whoever books for any practitioner hands it to another.
class AppointmentDeskDetail extends StatelessWidget {
  const AppointmentDeskDetail({
    required this.session,
    required this.practitioner,
    required this.rosterShown,
    this.onReassign,
    super.key,
  });

  final BookableSession session;

  /// The practitioner's name, as the grid's column names them.
  final String practitioner;

  /// Whether the caller may see the rosters (the server checks the read).
  final bool rosterShown;

  /// Hands the appointment to another practitioner; null when the caller may not (the server checks it again), or the
  /// appointment is over.
  final VoidCallback? onReassign;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    final day = format.dates(DateShape.weekdayMonthDay).format(format.wall(session.startsAt));
    return ListView(
      key: ValueKey('appointment-desk-detail-${session.id}'),
      padding: AppSpacing.gutterAll,
      children: [
        Text(session.serviceName, style: theme.textTheme.titleLarge),
        const FormGap.small(),
        Text('$day · ${format.time(session.startsAt)} – ${format.time(session.endsAt)}'),
        const FormGap.small(),
        Text(l10n.appointmentDeskPractitioner(practitioner)),
        const FormGap.small(),
        // an appointment given online names no room
        Text(session.roomName.isEmpty ? l10n.sessionPlannerOnline : l10n.appointmentDeskRoom(session.roomName)),
        if (onReassign case final reassign?) ...[
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              key: const ValueKey('appointment-desk-reassign'),
              icon: const Icon(Icons.swap_horiz),
              label: Text(l10n.appointmentReassignAction),
              onPressed: reassign,
            ),
          ),
        ],
        if (rosterShown) ...[
          const FormGap(),
          Text(l10n.appointmentDeskPeople, style: theme.textTheme.bodySmall),
          const FormGap.small(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('appointment-desk-roster'),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(l10n.sessionRosterTitle),
              onPressed: () => context.push(Routes.sessionRosterOf(session.id)),
            ),
          ),
        ],
      ],
    );
  }
}
