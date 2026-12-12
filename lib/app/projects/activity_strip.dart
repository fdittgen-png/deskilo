// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'projects.dart';

/// The same seat, its desk, its office and its level intersect. Two
/// siblings sharing a parent do not.
bool relatedResource(Map<String, String> parents, String? a, String? b) {
  if (a == null || b == null) return false;
  bool contains(String node, String target) {
    final seen = <String>{};
    String? at = node;
    while (at != null && seen.add(at)) {
      if (at == target) return true;
      at = parents[at];
    }
    return false;
  }

  return contains(a, b) || contains(b, a);
}

class ActivityStrip extends ConsumerWidget {
  const ActivityStrip({super.key, this.day, this.resource, this.reserve = false});
  final DateTime? day;
  final String? resource;
  final bool reserve;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cal = ref.watch(readyWorkspaceContextProvider)?.calendar;
    final w = ref.watch(currentWorkspaceProvider).value;
    if (cal == null || w == null) return const SizedBox.shrink();
    final d = day ?? cal.dateOf(ref.watch(clockProvider).now());
    final date = isoDay(d);
    final f = ref.watch(enabledFeaturesSyncProvider);
    final rights = ref.watch(myPermissionsProvider);
    final places = f.contains(WorkspaceFeature.placeBooking);
    final sessions = f.contains(WorkspaceFeature.sessions);
    final manage = sessions && rights.contains(WorkspacePermission.manageServices);
    final t = _words(context);
    final l = context.l10n;
    final from = cal.at(d.year, d.month, d.day);
    final to = cal.at(d.year, d.month, d.day + 1);
    final key = (workspaceId: w.id, from: from as DateTime, to: to as DateTime);
    final classes = manage ? ref.watch(sessionPlanWeekProvider(key)) : null;
    final rooms = manage ? ref.watch(sessionRoomsProvider(w.id)) : null;
    final ids = {for (final r in rooms?.value ?? const <Never>[]) r.id: r.place?.id};
    final titles = {for (final r in rooms?.value ?? const <Never>[]) r.id: r.name};
    final canBook = sessions && rights.contains(WorkspacePermission.makeReservations);
    final publicClasses = !manage && canBook ? ref.watch(upcomingSessionsProvider(w.id)) : null;
    final list = <({String title, String? at, DateTime start, DateTime end, String route})>[];
    String route(String id) => rights.contains(WorkspacePermission.viewRoster)
        ? Routes.sessionRosterOf(id)
        : canBook
        ? '${Routes.sessionBooking}?session=$id'
        : Routes.sessionTimetable;
    for (final s in classes?.value ?? const <Never>[]) {
      if (!s.state.isOff)
        list.add((
          title: "${s.serviceName} · ${titles[s.roomId] ?? ''}",
          at: ids[s.roomId],
          start: s.startsAt,
          end: s.endsAt,
          route: route(s.id),
        ));
    }
    for (final s in publicClasses?.value ?? const <Never>[]) {
      if (s.startsAt.isBefore(to) && s.endsAt.isAfter(from))
        list.add((
          title: "${s.serviceName} · ${s.roomName}",
          at: s.placeId,
          start: s.startsAt,
          end: s.endsAt,
          route: route(s.id),
        ));
    }
    String stamp(DateTime instant) => DateFormat.Hm().format(cal.wall(instant));
    void inspect() => showDialog<void>(
      context: context,
      builder: (_) => _ResourceDiary(
        day: d,
        initial: resource,
        events: list,
        failed: classes?.hasError == true || rooms?.hasError == true || publicClasses?.hasError == true,
      ),
    );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (places || sessions)
              TextButton.icon(
                onPressed: classes?.isLoading == true || rooms?.isLoading == true || publicClasses?.isLoading == true
                    ? null
                    : inspect,
                icon: const Icon(Icons.view_timeline_outlined),
                label: Text(
                  '${t('Resource agenda')} · ${DateFormat.MMMd(Localizations.localeOf(context).toLanguageTag()).format(d)}',
                ),
              ),
            if (places && !reserve)
              TextButton.icon(
                onPressed: () => context.go('/reserve?day=$date'),
                icon: const Icon(Icons.event_seat_outlined),
                label: Text(t('Reserve')),
              ),
            if (reserve)
              TextButton.icon(
                onPressed: () => context.go('/calendar?day=$date'),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(t('Calendar')),
              ),
            if (manage)
              TextButton(onPressed: () => context.push(Routes.sessionTimetable), child: Text(l.sessionTimetableTitle)),
            if (canBook)
              TextButton(
                onPressed: () => context.go('${Routes.sessionBooking}?day=$date'),
                child: Text(l.sessionBookingTitle),
              ),
            ProjectEntry(day: d, compact: true),
            if (reserve)
              for (final e in list)
                ActionChip(label: Text('${stamp(e.start)}  ${e.title}'), onPressed: () => context.push(e.route)),
          ],
        ),
      ),
    );
  }
}

typedef _Occurrence = ({String title, String? at, DateTime start, DateTime end, String route});

class _ResourceDiary extends ConsumerStatefulWidget {
  const _ResourceDiary({required this.day, required this.initial, required this.events, required this.failed});
  final DateTime day;
  final String? initial;
  final List<_Occurrence> events;
  final bool failed;
  @override
  ConsumerState<_ResourceDiary> createState() => _ResourceDiaryState();
}

class _ResourceDiaryState extends ConsumerState<_ResourceDiary> {
  late String? filter = widget.initial;
  @override
  Widget build(BuildContext context) {
    final t = _words(context);
    final id = ref.watch(currentWorkspaceProvider).value?.id;
    final cal = ref.watch(readyWorkspaceContextProvider)?.calendar;
    if (cal == null || id == null) return const SizedBox.shrink();
    final date = isoDay(widget.day);
    final places = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking);
    final parents = <String, String>{};
    final names = <String, String>{};
    final bookings = places ? ref.watch(reservationsForDayProvider(date)) : null;
    final levels = places ? ref.watch(levelsProvider) : null;
    bool failed = widget.failed || bookings?.hasError == true || levels?.hasError == true;
    bool loading = bookings?.isLoading == true || levels?.isLoading == true;
    for (final lv in levels?.value ?? const <Never>[]) {
      names[lv.id] = lv.name;
      final plan = ref.watch(floorPlanProvider(lv.id));
      failed = failed || plan.hasError;
      loading = loading || plan.isLoading;
      final p = plan.value;
      if (p == null) continue;
      void add(String key, String parent, String label) {
        parents[key] = parent;
        names[key] = '${names[parent] ?? ''} / $label';
      }

      for (final o in p.offices) {
        add(o.id, lv.id, o.name);
      }
      for (final d in p.desks) {
        add(d.id, d.officeId, d.name);
      }
      for (final s in p.seats) {
        add(s.id, s.deskId, s.name);
      }
    }
    final rows = [...widget.events];
    for (final r in bookings?.value ?? const <Never>[]) {
      if (!r.held) continue;
      final key = r.seatId ?? r.deskId ?? r.officeId ?? r.levelId;
      rows.add((
        title: r.spaceLabel ?? t('Reservation'),
        at: key,
        start: r.startsAt,
        end: r.endsAt,
        route: Routes.reservation(r.id),
      ));
    }
    final can = _allowed(ref);
    final scope = (id: id, demo: DemoEnvironment.maybeOf(context) != null);
    final projects = can ? ref.watch(_projects(scope)) : null;
    failed = failed || projects?.hasError == true;
    loading = loading || projects?.isLoading == true;
    for (final p in projects?.value ?? <_Row>[]) {
      for (final e in _entries(p)) {
        if (e['day'] != date || e['visible'] != true) continue;
        final d = widget.day;
        final minute = e['start'] as int;
        final start = cal.at(d.year, d.month, d.day, minute ~/ 60, minute % 60);
        rows.add((
          title: "${_data(p)['name']} · ${e['name']}",
          at: e['resource'] as String?,
          start: start,
          end: start.add(Duration(minutes: e['minutes'] as int)),
          route: 'project/${p['id']}',
        ));
      }
    }
    rows.sort((a, b) => a.start.compareTo(b.start));
    final visible = rows.where((e) => filter == null || relatedResource(parents, e.at, filter));
    final nav = GoRouter.of(context);
    String stamp(DateTime d) => DateFormat.Hm().format(cal.wall(d));
    void go(String path) {
      Navigator.pop(context);
      nav.push(path);
    }

    return AlertDialog(
      title: Text('${t('Resource agenda')} · ${_dayLabel(context, date)}'),
      content: SizedBox(
        width: 660,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (names.isNotEmpty)
                DropdownButton<String>(
                  isExpanded: true,
                  value: names.containsKey(filter) ? filter : '',
                  items: [
                    DropdownMenuItem(value: '', child: Text(context.l10n.calendarDeskAll)),
                    for (final n in names.entries)
                      DropdownMenuItem(
                        value: n.key,
                        child: Text(n.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => filter = v == '' ? null : v),
                ),
              if (loading) const LinearProgressIndicator(),
              if (failed || filter != null && rows.any((e) => e.at == null))
                Text(t('Some activities have no visible resource')),
              if (!loading && visible.isEmpty) Text(t('No matching activities')),
              for (final e in visible)
                ListTile(
                  leading: Text('${stamp(e.start)}\n${stamp(e.end)}'),
                  title: Text(e.title),
                  subtitle: names[e.at] == null ? null : Text(names[e.at]!),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    if (e.route.startsWith('project/')) {
                      final currency = ref.read(currentWorkspaceProvider).requireValue!.currencyCode;
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _Projects(
                            scope: scope,
                            day: widget.day,
                            initial: e.route.split('/').last,
                            add: false,
                            currency: currency,
                          ),
                        ),
                      );
                    } else {
                      go(e.route);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (places)
          TextButton(
            onPressed: () => go('/reserve?day=$date${filter == null ? '' : '&resource=$filter'}'),
            child: Text(t('Reserve')),
          ),
        if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions))
          TextButton(
            onPressed: () => go('/calendar?board=sessions&day=$date'),
            child: Text(context.l10n.sessionBookingTitle),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
