// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:go_router/go_router.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/places/place_class_span.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/business_calendar.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/loading_view.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/plan/providers/plan_focus_controller.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/widgets/booking_range_text.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'resource_agenda_places.dart';

/// The sheet the agenda button opens: the day's bookings, classes and class spans of one resource or all.
class ResourceAgendaPanel extends ConsumerStatefulWidget {
  const ResourceAgendaPanel(this.day, this.resource, {super.key});
  final String? resource;
  final DateTime day;
  @override
  ConsumerState<ResourceAgendaPanel> createState() => _PanelState();
}

class _PanelState extends ConsumerState<ResourceAgendaPanel> {
  late String? id = widget.resource;
  /// The business's calendar, from its context (#4795: not the process-wide static); the device's until it is read.
  WorkspaceCalendar? get _calendar => ref.read(businessCalendarProvider);
  String time(DateTime t) => businessWallOf(_calendar, t).toString().substring(11, 16);
  DateTime _at(DateTime day, [int hour = 0]) => businessAt(_calendar, day.year, day.month, day.day, hour);

  void _jump(String path) {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    unawaited(router.push<void>(path));
  }

  void _reserve(ResourceAgendaPlaces places, String date) {
    final router = GoRouter.of(context);
    final target = places.target(id);
    if (target != null) {
      ref.read(planFocusControllerProvider.notifier).setFocus(target);
    }
    Navigator.pop(context);
    final chosen = id;
    router.go('${Routes.reserve}?day=$date${chosen == null ? '' : '&resource=${places.reserved(chosen)}'}');
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(currentWorkspaceProvider).value;
    if (w == null) return const LoadingView();
    final day = widget.day;
    final key = (
      workspaceId: w.id,
      from: _at(day).toUtc(),
      to: _at(DateTime(day.year, day.month, day.day + 1)).toUtc(),
    );
    final sessions = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions);
    final perms = ref.watch(myPermissionsProvider);
    final staff = perms.contains(WorkspacePermission.manageServices) || perms.contains(WorkspacePermission.viewRoster);
    final levels = ref.watch(levelsProvider);
    final bookings = ref.watch(reservationsForDayProvider(dayKeyOf(day)));
    final rooms = sessions && staff ? ref.watch(sessionRoomsProvider(w.id)) : null;
    final plan = sessions && staff ? ref.watch(sessionPlanWeekProvider(key)) : null;
    final spans = sessions ? ref.watch(placeClassSpansProvider(key)) : null;
    final reads = <AsyncValue<Object?>?>[levels, bookings, rooms, plan, spans];
    final sources = <ProviderOrFamily>[
      levelsProvider,
      reservationsForDayProvider(dayKeyOf(day)),
      if (rooms != null) sessionRoomsProvider(w.id),
      if (plan != null) sessionPlanWeekProvider(key),
      if (spans != null) placeClassSpansProvider(key),
    ];
    final places = ResourceAgendaPlaces();
    final at = _at(day, 9);
    for (final level in levels.value ?? const <Level>[]) { // empty-ok: a failed read shows the "could not be loaded" line
      final read = ref.watch(floorPlanProvider(level.id));
      reads.add(read);
      sources.add(floorPlanProvider(level.id));
      places.addLevel(level, read.value, at);
    }
    for (final room in rooms?.value ?? const <SessionRoom>[]) { // empty-ok: a failed read shows the "could not be loaded" line
      places.addRoom(room);
    }
    final date = day.toIso8601String().split('T').first;
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        ..._choice(places, day, date, sessions: sessions, timetable: perms.contains(WorkspacePermission.manageServices)),
        if (reads.any((r) => r?.isLoading ?? false)) const LinearProgressIndicator(),
        ?_failure(reads, sources),
        ..._bookingTiles(places, bookings.value ?? const []), // empty-ok: a failed read shows the "could not be loaded" line
        ..._sessionTiles(places, plan?.value ?? const [], roster: perms.contains(WorkspacePermission.viewRoster)), // empty-ok: a failed read shows the "could not be loaded" line
        ..._spanTiles(places, spans?.value ?? const [], plan?.value ?? const [], date), // empty-ok: a failed read shows the "could not be loaded" line
      ],
    );
  }

  /// The first failed read without a value, said as the agenda being incomplete, with Try again repeating every read.
  Widget? _failure(List<AsyncValue<Object?>?> reads, List<ProviderOrFamily> sources) {
    final failed = reads.firstWhere((r) => r != null && r.hasError && !r.hasValue, orElse: () => null);
    if (failed == null) return null;
    return ReadFailureBanner(
      error: failed.error!,
      refusal: context.l10n.resourceAgendaPartial,
      onRetry: () => sources.forEach(ref.invalidate),
    );
  }

  /// The heading, the place chosen and the ways out: reserve it, its classes, the timetable.
  List<Widget> _choice(ResourceAgendaPlaces places, DateTime day, String date, {required bool sessions, required bool timetable}) => [
    ListTile(title: Text(context.l10n.resourceAgendaTitle(appFormatOf(context).calendarDay(day))), trailing: const CloseButton()),
    AppDropdownField<String>(
      key: const ValueKey('resource-agenda-resource'),
      label: context.l10n.resourceAgendaResource,
      value: places.names.containsKey(id) ? id : '',
      items: [
        ('', context.l10n.resourceAgendaAll),
        for (final n in places.names.keys) (n, places.label(n)),
      ],
      onChanged: (v) => setState(() => id = v == '' ? null : v),
    ),
    Wrap(
      spacing: AppSpacing.sm,
      children: [
        FilledButton(
          key: const ValueKey('resource-agenda-go'),
          onPressed: id != null && places.target(id) == null ? null : () => _reserve(places, date),
          child: Text(context.l10n.planReserveButton),
        ),
        if (sessions)
          TextButton(
            key: const ValueKey('resource-agenda-classes'),
            onPressed: () => _jump('${Routes.sessionBooking}?day=$date'),
            child: Text(context.l10n.sessionBookingTitle),
          ),
        if (sessions && timetable)
          TextButton(
            key: const ValueKey('resource-agenda-timetable'),
            onPressed: () => _jump(Routes.sessionTimetable),
            child: Text(context.l10n.sessionTimetableTitle),
          ),
      ],
    ),
  ];

  Iterable<Widget> _bookingTiles(ResourceAgendaPlaces places, List<Reservation> bookings) sync* {
    for (final b in bookings) {
      final place = b.seatId ?? b.deskId ?? b.officeId ?? b.levelId;
      if (!b.held || !places.matches(id, place)) continue;
      yield ListTile(
        key: ValueKey('resource-agenda-booking-${b.id}'),
        leading: const Icon(Icons.event_seat_outlined),
        title: Text(places.names[place] ?? 'Booking'),
        subtitle: Text(bookingRangeText(context, businessClockFormatOf(context), context.l10n, b.startsAt, b.endsAt)),
        onTap: () => _jump(Routes.reservation(b.id)),
      );
    }
  }

  Iterable<Widget> _sessionTiles(ResourceAgendaPlaces places, List<PlannedSession> plan, {required bool roster}) sync* {
    for (final s in plan) {
      if (s.state.isOff || !places.matches(id, s.roomId == null ? null : places.parent[s.roomId] ?? s.roomId)) {
        continue;
      }
      yield ListTile(
        key: ValueKey('resource-agenda-session-${s.id}'),
        leading: const Icon(Icons.groups_outlined),
        title: Text(s.serviceName),
        subtitle: Text('${time(s.startsAt)} – ${time(s.endsAt)} · ${places.names[s.roomId] ?? "—"}'),
        onTap: () => _jump(roster ? Routes.sessionRosterOf(s.id) : Routes.sessionTimetable),
      );
    }
  }

  Iterable<Widget> _spanTiles(ResourceAgendaPlaces places, List<PlaceClassSpan> spans, List<PlannedSession> plan, String date) sync* {
    for (final span in spans) {
      final planned = plan.any(
        (s) => places.parent[s.roomId] == span.placeId && s.serviceName == span.title && span.overlaps(s.startsAt, s.endsAt),
      );
      if (!places.matches(id, span.placeId) || planned) continue;
      yield ListTile(
        key: ValueKey('resource-agenda-span-${span.placeId}-${span.startsAt.toIso8601String()}'),
        leading: const Icon(Icons.groups_outlined),
        title: Text(span.title),
        subtitle: Text('${time(span.startsAt)} – ${time(span.endsAt)} · ${places.names[span.placeId] ?? "—"}'),
        onTap: () => _jump('${Routes.sessionBooking}?day=$date'),
      );
    }
  }
}
