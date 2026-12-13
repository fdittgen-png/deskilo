// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/routes.dart';
import '../../../core/places/place_class_span.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/loading_view.dart';
import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/level.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../plan/providers/plan_focus_controller.dart';
import '../../sessions/domain/session_plan.dart';
import '../../sessions/providers/session_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/reservation.dart';
import '../providers/reservation_providers.dart';
import 'place_relationship.dart';

class ResourceAgenda extends ConsumerWidget {
  const ResourceAgenda(this.day, {super.key, this.compact = false, this.resource});
  final DateTime day;
  final bool compact;
  final String? resource;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(enabledFeaturesSyncProvider);
    if (!enabled.contains(WorkspaceFeature.placeBooking)) {
      return const SizedBox.shrink();
    }
    void open() => unawaited(showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          FractionallySizedBox(heightFactor: .82, child: _Panel(day, resource)),
    ));
    if (compact) {
      return IconButton(
        key: const ValueKey('resource-agenda-open'),
        tooltip: 'Resource reservations',
        onPressed: open,
        icon: const Icon(Icons.meeting_room_outlined),
      );
    }
    return TextButton.icon(
      key: const ValueKey('resource-agenda-open-wide'),
      onPressed: open,
      icon: const Icon(Icons.meeting_room_outlined),
      label: const Text('Reservations & classes'),
    );
  }
}

class _Panel extends ConsumerStatefulWidget {
  const _Panel(this.day, this.resource);
  final String? resource;
  final DateTime day;
  @override
  ConsumerState<_Panel> createState() => _PanelState();
}

/// The places and rooms of the day by id: their names, the place each sits in, and where the plan opens on it.
class _Places {
  final parent = <String, String>{};
  final names = <String, String>{};
  final focus = <String, PlanFocus>{};

  void addLevel(Level level, FloorPlan? floor, DateTime at) {
    names[level.id] = level.name;
    focus[level.id] = PlanFocus(levelId: level.id, wholeLevel: true, at: at);
    if (floor == null) return;
    for (final o in floor.offices) {
      names[o.id] = o.name;
      parent[o.id] = level.id;
      focus[o.id] = PlanFocus(levelId: level.id, officeId: o.id, at: at);
    }
    for (final d in floor.desks) {
      names[d.id] = d.name;
      parent[d.id] = d.officeId;
      focus[d.id] = PlanFocus(levelId: level.id, deskId: d.id, at: at);
    }
    for (final s in floor.seats) {
      names[s.id] = s.name;
      parent[s.id] = s.deskId;
      focus[s.id] = PlanFocus(levelId: level.id, seatId: s.id, at: at);
    }
  }

  void addRoom(SessionRoom room) {
    names[room.id] = room.name;
    final place = room.place?.id;
    if (place != null) parent[room.id] = place;
  }

  /// Where the plan opens for [id]: its own place, or the place its room sits in.
  PlanFocus? target(String? id) => focus[id] ?? focus[parent[id]];

  /// The place the hub reserves for [id]: itself when the plan holds it, else the place its room sits in.
  String? reserved(String id) => focus.containsKey(id) ? id : parent[id];

  /// Whether [place] is the chosen [id], inside it or around it (a room counts as the place it sits in).
  bool matches(String? id, String? place) =>
      relatedPlace(parent, id, place) ||
      relatedPlace(parent, id != null && !focus.containsKey(id) && parent.containsKey(id) ? parent[id] : id, place);

  /// [id]'s name after the name of the place it sits in.
  String label(String id) => [if (names[parent[id]] != null) names[parent[id]], names[id]].join(' / ');
}

class _PanelState extends ConsumerState<_Panel> {
  late String? id = widget.resource;
  /// The business's calendar, from its context (#4795: not the process-wide static); the device's until it is read.
  WorkspaceCalendar? get _calendar => ref.read(readyWorkspaceContextProvider)?.calendar;
  String time(DateTime t) => (_calendar?.wall(t) ?? t.toLocal()).toString().substring(11, 16);
  DateTime _at(DateTime day, [int hour = 0]) =>
      _calendar?.at(day.year, day.month, day.day, hour) ?? DateTime(day.year, day.month, day.day, hour);

  void _jump(String path) {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    unawaited(router.push<void>(path));
  }

  void _reserve(_Places places, String date) {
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
    final places = _Places();
    final at = _at(day, 9);
    for (final level in levels.value ?? const <Level>[]) { // empty-ok: a failed read shows the "could not be loaded" line
      final read = ref.watch(floorPlanProvider(level.id));
      reads.add(read);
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
        if (reads.any((r) => r?.hasError ?? false))
          const Text('Some resources could not be loaded. Availability is incomplete.'),
        ..._bookingTiles(places, bookings.value ?? const []), // empty-ok: a failed read shows the "could not be loaded" line
        ..._sessionTiles(places, plan?.value ?? const [], roster: perms.contains(WorkspacePermission.viewRoster)), // empty-ok: a failed read shows the "could not be loaded" line
        ..._spanTiles(places, spans?.value ?? const [], plan?.value ?? const [], date), // empty-ok: a failed read shows the "could not be loaded" line
      ],
    );
  }

  /// The heading, the place chosen and the ways out: reserve it, its classes, the timetable.
  List<Widget> _choice(_Places places, DateTime day, String date, {required bool sessions, required bool timetable}) => [
    ListTile(title: Text('Resource agenda · ${dayKeyOf(day)}'), trailing: const CloseButton()),
    DropdownButtonFormField<String>(
      key: const ValueKey('resource-agenda-resource'),
      isExpanded: true,
      initialValue: places.names.containsKey(id) ? id : '',
      decoration: const InputDecoration(labelText: 'Place or class room'),
      items: [
        const DropdownMenuItem(value: '', child: Text('All resources')),
        for (final n in places.names.keys) DropdownMenuItem(value: n, child: Text(places.label(n))),
      ],
      onChanged: (v) => setState(() => id = v == '' ? null : v),
    ),
    Wrap(
      spacing: AppSpacing.sm,
      children: [
        FilledButton(
          key: const ValueKey('resource-agenda-go'),
          onPressed: id != null && places.target(id) == null ? null : () => _reserve(places, date),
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

  Iterable<Widget> _bookingTiles(_Places places, List<Reservation> bookings) sync* {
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

  Iterable<Widget> _sessionTiles(_Places places, List<PlannedSession> plan, {required bool roster}) sync* {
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

  Iterable<Widget> _spanTiles(_Places places, List<PlaceClassSpan> spans, List<PlannedSession> plan, String date) sync* {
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
