// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/member_absences.dart';
import '../domain/session_roster.dart';
import '../providers/member_absence_providers.dart';
import '../providers/session_booking_providers.dart';
import 'appointment_reassign_sheet.dart';
import 'roster_refusal_text.dart';
import 'session_substitute_sheet.dart';

/// A session an absence touches: what it is, who is booked, whether somebody is left to teach it, and the acts that
/// exist for it. The absence itself changes none of them.
class TouchedSessionTile extends ConsumerWidget {
  const TouchedSessionTile({super.key, required this.workspaceId, required this.session, required this.own, this.away = ''});

  final String workspaceId;
  final TouchedSession session;

  /// Whether the absence is the reader's own: they ask for a substitute, whoever plans does the rest.
  final bool own;

  /// Who is away, where the list is about more than one person.
  final String away;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final s = session;
    final day = format.wall(s.startsAt);
    final when = '${format.dates(DateShape.weekdayDate).format(day)} ${format.time(s.startsAt)}';
    final people = [for (final p in s.people ?? const <TouchedPlace>[]) p.person].join(', '); // empty-ok: not told
    final plans = ref.watch(plansSessionsProvider);
    final spoken = '${s.service}, $when';
    Widget act(String name, String label, VoidCallback onPressed) => TextButton(
      key: ValueKey('touched-$name-${s.sessionId}'),
      onPressed: onPressed,
      child: Text(label, semanticsLabel: l10n.sessionActOn(label, spoken)),
    );
    return Column(
      key: ValueKey('touched-${s.sessionId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text('$when · ${s.service}', style: Theme.of(context).textTheme.titleSmall),
        if (away.isNotEmpty) Text(l10n.absencePersonAway(away)),
        Text(l10n.absenceBooked(s.booked)),
        if (people.isNotEmpty) Text(people),
        if (s.teaches) Text(s.otherTeacher ? l10n.absenceOtherTeacher : l10n.absenceNoTeacher),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            if (own && s.startsAt.isAfter(ref.watch(clockProvider).now()))
              act('substitute', l10n.sessionSubstituteAsk, () => unawaited(_askSubstitute(context))),
            if (plans && s.kind == TouchedKind.appointment) ...[
              act('reassign', l10n.absenceReassign, () => unawaited(_reassign(context, ref))),
              // an appointment is moved and called off where its one person stands
              act('people', l10n.absencePeople, () => unawaited(_leave(context, ref, Routes.sessionRosterOf(s.sessionId)))),
            ],
            if (plans && (s.kind == TouchedKind.lesson || s.kind == TouchedKind.course))
              // the planner is a page of the main menu: it is gone to, for laid over another page it would stand there twice
              act('planner', l10n.absencePlanner, () => context.go(Routes.calendarSessionsOn(day))),
          ],
        ),
      ],
    );
  }

  /// Opens the page where the session is changed and, once the reader is back, reads what is still open.
  Future<void> _leave(BuildContext context, WidgetRef ref, String to) async {
    await context.push(to);
    if (context.mounted) readAbsencesAgain(ref);
  }

  /// Asks those who plan for a substitute, as from the reader's own week.
  Future<void> _askSubstitute(BuildContext context) => showSubstituteSheet(
    context,
    workspaceId: workspaceId,
    session: RosterDaySession(
      id: session.sessionId,
      startsAt: session.startsAt,
      endsAt: session.endsAt,
      state: RosterSessionState.scheduled,
      service: session.service,
      practitioner: '',
      capacity: 0,
      booked: session.booked,
      attended: 0,
    ),
  );

  /// Hands the appointment to somebody else in the sheet the appointments page uses.
  Future<void> _reassign(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    try {
      final port = ref.read(sessionBookingPortProvider);
      final (services, sessions) = await (
        ref.read(appointmentServicesProvider(workspaceId).future),
        port.upcoming(workspaceId, from: session.startsAt, to: session.endsAt),
      ).wait;
      final found = sessions.where((s) => s.id == session.sessionId).firstOrNull;
      if (!context.mounted) return;
      if (found == null) return readAbsencesAgain(ref);
      final done = await AppointmentReassignSheet.open(
        context,
        ref,
        workspaceId: workspaceId,
        session: found,
        services: services,
      );
      if (done && context.mounted) readAbsencesAgain(ref);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the appointment could not be read to hand it on', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, sessionNotDoneText(l10n, e));
    }
  }
}
