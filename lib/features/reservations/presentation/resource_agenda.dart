// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'place_relationship.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/workspace_time.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../plan/providers/plan_focus_controller.dart';
import '../../sessions/providers/session_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/reservation_providers.dart';

class ResourceAgenda extends ConsumerWidget {
  const ResourceAgenda(this.day, {super.key, this.compact = false, this.resource});
  final DateTime day;
  final bool compact;
  final String? resource;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(enabledFeaturesSyncProvider);
    if (!enabled.contains(WorkspaceFeature.placeBooking))
      return const SizedBox.shrink();
    void open() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          FractionallySizedBox(heightFactor: .82, child: _Panel(day, resource)),
    );
    if (compact)
      return IconButton(
        key: const ValueKey('resource-agenda-open'),
        tooltip: 'Resource reservations',
        onPressed: open,
        icon: const Icon(Icons.meeting_room_outlined),
      );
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

class _PanelState extends ConsumerState<_Panel> {
  late String? id = widget.resource;
  String time(DateTime t) => WorkspaceTime.wall(t).toString().substring(11, 16);
  @override
  Widget build(BuildContext context) {
    final w = ref.watch(currentWorkspaceProvider).value;
    if (w == null) return const Center(child: CircularProgressIndicator());
    final day = widget.day;
    final date = day.toIso8601String().split('T').first;
    final classes = '${Routes.sessionBooking}?day=$date';
    final from = WorkspaceTime.at(day.year, day.month, day.day);
    final to = WorkspaceTime.at(day.year, day.month, day.day + 1);
    final key = (workspaceId: w.id, from: from.toUtc(), to: to.toUtc());
    final levels = ref.watch(levelsProvider);
    final bookings = ref.watch(reservationsForDayProvider(dayKeyOf(day)));
    final sessions = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.sessions);
    final perms = ref.watch(myPermissionsProvider);
    final staff =
        perms.contains(WorkspacePermission.manageServices) ||
        perms.contains(WorkspacePermission.viewRoster);
    final rooms = sessions && staff
        ? ref.watch(sessionRoomsProvider(w.id))
        : null;
    final plan = sessions && staff
        ? ref.watch(sessionPlanWeekProvider(key))
        : null;
    final spans = sessions ? ref.watch(placeClassSpansProvider(key)) : null;
    final parent = <String, String>{};
    final names = <String, String>{};
    final focus = <String, PlanFocus>{};
    final at = WorkspaceTime.at(day.year, day.month, day.day, 9);
    bool failed = [
      levels,
      bookings,
      rooms,
      plan,
      spans,
    ].any((r) => r?.hasError ?? false);
    bool loading = [
      levels,
      bookings,
      rooms,
      plan,
      spans,
    ].any((r) => r?.isLoading ?? false);
    for (final level in levels.value ?? const <Never>[]) {
      names[level.id] = level.name;
      focus[level.id] = PlanFocus(levelId: level.id, wholeLevel: true, at: at);
      final read = ref.watch(floorPlanProvider(level.id));
      failed |= read.hasError;
      loading |= read.isLoading;
      final floor = read.value;
      if (floor == null) continue;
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
    for (final room in rooms?.value ?? const <Never>[]) {
      names[room.id] = room.name;
      final place = room.place?.id;
      if (place != null) parent[room.id] = place;
    }
    final target = focus[id] ?? focus[parent[id]];
    bool matches(String? place) =>
        relatedPlace(parent, id, place) ||
        relatedPlace(
          parent,
          id != null && !focus.containsKey(id) && parent.containsKey(id)
              ? parent[id]
              : id,
          place,
        );
    void jump(String path) {
      final router = GoRouter.of(context);
      Navigator.pop(context);
      router.push<void>(path);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          title: Text('Resource agenda · ${dayKeyOf(day)}'),
          trailing: const CloseButton(),
        ),
        DropdownButtonFormField<String>(
          key: const ValueKey('resource-agenda-resource'),
          isExpanded: true,
          initialValue: names.containsKey(id) ? id : '',
          decoration: const InputDecoration(labelText: 'Place or class room'),
          items: [
            const DropdownMenuItem(value: '', child: Text('All resources')),
            for (final n in names.entries)
              DropdownMenuItem(
                value: n.key,
                child: Text(
                  [
                    if (names[parent[n.key]] != null) names[parent[n.key]],
                    n.value,
                  ].join(' / '),
                ),
              ),
          ],
          onChanged: (v) => setState(() => id = v == '' ? null : v),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              key: const ValueKey('resource-agenda-go'),
              onPressed: id != null && target == null
                  ? null
                  : () {
                      final router = GoRouter.of(context);
                      if (target != null)
                        ref
                            .read(planFocusControllerProvider.notifier)
                            .setFocus(target);
                      Navigator.pop(context);
                      router.go('${Routes.reserve}?day=$date${id == null ? '' : '&resource=${focus.containsKey(id) ? id : parent[id]}'}');
                    },
              child: const Text('Reserve'),
            ),
            if (sessions)
              TextButton(
                key: const ValueKey('resource-agenda-classes'),
                onPressed: () => jump(classes),
                child: const Text('Classes'),
              ),
            if (sessions && perms.contains(WorkspacePermission.manageServices))
              TextButton(
                key: const ValueKey('resource-agenda-timetable'),
                onPressed: () => jump(Routes.sessionTimetable),
                child: const Text('Timetable'),
              ),
          ],
        ),
        if (loading) const LinearProgressIndicator(),
        if (failed)
          const Text(
            'Some resources could not be loaded. Availability is incomplete.',
          ),
        for (final b in bookings.value ?? const <Never>[])
          if (b.held &&
              matches(b.seatId ?? b.deskId ?? b.officeId ?? b.levelId))
            ListTile(
              key: ValueKey('resource-agenda-booking-${b.id}'),
              leading: const Icon(Icons.event_seat_outlined),
              title: Text(
                names[b.seatId ?? b.deskId ?? b.officeId ?? b.levelId] ??
                    'Booking',
              ),
              subtitle: Text('${time(b.startsAt)} – ${time(b.endsAt)}'),
              onTap: () => jump(Routes.reservation(b.id)),
            ),
        for (final s in plan?.value ?? const <Never>[])
          if (!s.state.isOff &&
              matches(s.roomId == null ? null : parent[s.roomId] ?? s.roomId))
            ListTile(
              key: ValueKey('resource-agenda-session-${s.id}'),
              leading: const Icon(Icons.groups_outlined),
              title: Text(s.serviceName),
              subtitle: Text(
                '${time(s.startsAt)} – ${time(s.endsAt)} · ${names[s.roomId] ?? "—"}',
              ),
              onTap: () => jump(
                perms.contains(WorkspacePermission.viewRoster)
                    ? Routes.sessionRosterOf(s.id)
                    : Routes.sessionTimetable,
              ),
            ),
        for (final span in spans?.value ?? const <Never>[])
          if (matches(span.placeId) &&
              !(plan?.value?.any(
                    (s) =>
                        parent[s.roomId] == span.placeId &&
                        s.serviceName == span.title &&
                        span.overlaps(s.startsAt, s.endsAt),
                  ) ??
                  false))
            ListTile(
              key: ValueKey('resource-agenda-span-${span.placeId}-${span.startsAt.toIso8601String()}'),
              leading: const Icon(Icons.groups_outlined),
              title: Text(span.title),
              subtitle: Text(
                '${time(span.startsAt)} – ${time(span.endsAt)} · ${names[span.placeId] ?? "—"}',
              ),
              onTap: () => jump(classes),
            ),
      ],
    );
  }
}
