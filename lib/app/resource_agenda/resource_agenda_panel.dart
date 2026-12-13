// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/places/place_class_span.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/workspace_time.dart';
import '../../core/ui/loading_view.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/plan/providers/plan_focus_controller.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/sessions/domain/session_plan.dart';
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
  String time(DateTime t) => WorkspaceTime.wall(t).toString().substring(11, 16);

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
    router.go(
      '${Routes.reserve}?day=$date${chosen == null ? '' : '&resource=${places.reserved(chosen)}'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(currentWorkspaceProvider).value;
    if (w == null) return const LoadingView();
    final day = widget.day;
    final key = (
      workspaceId: w.id,
      from: WorkspaceTime.at(day.year, day.month, day.day).toUtc(),
      to: WorkspaceTime.at(day.year, day.month, day.day + 1).toUtc(),
    );
    final sessions = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.sessions);
    final perms = ref.watch(myPermissionsProvider);
    final staff =
        perms.contains(WorkspacePermission.manageServices) ||
        perms.contains(WorkspacePermission.viewRoster);
    final levels = ref.watch(levelsProvider);
    final bookings = ref.watch(reservationsForDayProvider(dayKeyOf(day)));
    final rooms = sessions && staff
        ? ref.watch(sessionRoomsProvider(w.id))
        : null;
    final plan = sessions && staff
        ? ref.watch(sessionPlanWeekProvider(key))
        : null;
    final spans = sessions ? ref.watch(placeClassSpansProvider(key)) : null;
    final reads = <AsyncValue<Object?>?>[levels, bookings, rooms, plan, spans];
    final places = ResourceAgendaPlaces();
    final at = WorkspaceTime.at(day.year, day.month, day.day, 9);
    for (final level in levels.value ?? const <Level>[]) {
      // empty-ok: a failed read shows the "could not be loaded" line
      final read = ref.watch(floorPlanProvider(level.id));
      reads.add(read);
      places.addLevel(level, read.value, at);
    }
    for (final room in rooms?.value ?? const <SessionRoom>[]) {
      // empty-ok: a failed read shows the "could not be loaded" line
      places.addRoom(room);
    }
    final date = day.toIso8601String().split('T').first;
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        ..._choice(
          places,
          day,
          date,
          sessions: sessions,
          timetable: perms.contains(WorkspacePermission.manageServices),
        ),
        if (reads.any((r) => r?.isLoading ?? false))
          const LinearProgressIndicator(),
        if (reads.any((r) => r?.hasError ?? false))
          const Text(
            'Some resources could not be loaded. Availability is incomplete.',
          ),
        ..._bookingTiles(
          places,
          bookings.value ?? const [],
        ), // empty-ok: a failed read shows the "could not be loaded" line
        ..._sessionTiles(
          places,
          plan?.value ?? const [],
          roster: perms.contains(WorkspacePermission.viewRoster),
        ), // empty-ok: a failed read shows the "could not be loaded" line
        ..._spanTiles(
          places,
          spans?.value ?? const [],
          plan?.value ?? const [],
          date,
        ), // empty-ok: a failed read shows the "could not be loaded" line
      ],
    );
  }

  /// The heading, the place chosen and the ways out: reserve it, its classes, the timetable.
  List<Widget> _choice(
    ResourceAgendaPlaces places,
    DateTime day,
    String date, {
    required bool sessions,
    required bool timetable,
  }) => [
    ListTile(
      title: Text('Resource agenda · ${dayKeyOf(day)}'),
      trailing: const CloseButton(),
    ),
    DropdownButtonFormField<String>(
      key: const ValueKey('resource-agenda-resource'),
      isExpanded: true,
      initialValue: places.names.containsKey(id) ? id : '',
      decoration: const InputDecoration(labelText: 'Place or class room'),
      items: [
        const DropdownMenuItem(value: '', child: Text('All resources')),
        for (final n in places.names.keys)
          DropdownMenuItem(value: n, child: Text(places.label(n))),
      ],
      onChanged: (v) => setState(() => id = v == '' ? null : v),
    ),
    Wrap(
      spacing: AppSpacing.sm,
      children: [
        FilledButton(
          key: const ValueKey('resource-agenda-go'),
          onPressed: id != null && places.target(id) == null
              ? null
              : () => _reserve(places, date),
          child: const Text('Reserve'),
        ),
        if (sessions)
          TextButton(
            key: const ValueKey('resource-agenda-classes'),
            onPressed: () => _jump('${Routes.sessionBooking}?day=$date'),
            child: const Text('Classes'),
          ),
        if (sessions && timetable)
          TextButton(
            key: const ValueKey('resource-agenda-timetable'),
            onPressed: () => _jump(Routes.sessionTimetable),
            child: const Text('Timetable'),
          ),
      ],
    ),
  ];

  Iterable<Widget> _bookingTiles(
    ResourceAgendaPlaces places,
    List<Reservation> bookings,
  ) sync* {
    for (final b in bookings) {
      final place = b.seatId ?? b.deskId ?? b.officeId ?? b.levelId;
      if (!b.held || !places.matches(id, place)) continue;
      yield ListTile(
        key: ValueKey('resource-agenda-booking-${b.id}'),
        leading: const Icon(Icons.event_seat_outlined),
        title: Text(places.names[place] ?? 'Booking'),
        subtitle: Text('${time(b.startsAt)} – ${time(b.endsAt)}'),
        onTap: () => _jump(Routes.reservation(b.id)),
      );
    }
  }

  Iterable<Widget> _sessionTiles(
    ResourceAgendaPlaces places,
    List<PlannedSession> plan, {
    required bool roster,
  }) sync* {
    for (final s in plan) {
      if (s.state.isOff ||
          !places.matches(
            id,
            s.roomId == null ? null : places.parent[s.roomId] ?? s.roomId,
          )) {
        continue;
      }
      yield ListTile(
        key: ValueKey('resource-agenda-session-${s.id}'),
        leading: const Icon(Icons.groups_outlined),
        title: Text(s.serviceName),
        subtitle: Text(
          '${time(s.startsAt)} – ${time(s.endsAt)} · ${places.names[s.roomId] ?? "—"}',
        ),
        onTap: () => _jump(
          roster ? Routes.sessionRosterOf(s.id) : Routes.sessionTimetable,
        ),
      );
    }
  }

  Iterable<Widget> _spanTiles(
    ResourceAgendaPlaces places,
    List<PlaceClassSpan> spans,
    List<PlannedSession> plan,
    String date,
  ) sync* {
    for (final span in spans) {
      final planned = plan.any(
        (s) =>
            places.parent[s.roomId] == span.placeId &&
            s.serviceName == span.title &&
            span.overlaps(s.startsAt, s.endsAt),
      );
      if (!places.matches(id, span.placeId) || planned) continue;
      yield ListTile(
        key: ValueKey(
          'resource-agenda-span-${span.placeId}-${span.startsAt.toIso8601String()}',
        ),
        leading: const Icon(Icons.groups_outlined),
        title: Text(span.title),
        subtitle: Text(
          '${time(span.startsAt)} – ${time(span.endsAt)} · ${places.names[span.placeId] ?? "—"}',
        ),
        onTap: () => _jump('${Routes.sessionBooking}?day=$date'),
      );
    }
  }
}
