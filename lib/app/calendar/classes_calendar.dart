// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of a business, for who plans them: a week of hours, a row for each room, teacher or project, a month or a
// list. A class carried to another time, room or teacher changes the business's draft, on its date or every week from it;
// members see nothing of it until the draft on the line below is published. Every change can be taken back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/calendar/calendar_uid.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../core/time/clock.dart';
import '../../core/ui/board/app_board.dart';
import '../../core/ui/board/board_file.dart';
import '../../core/ui/board/board_filters.dart';
import '../../core/ui/board/board_tools.dart';
import '../../core/ui/board/board_zones.dart' show BoardDay;
import '../../features/money/domain/service_item.dart' show onlineServiceIds;
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/class_calendar_file.dart' show classUid;
import '../../features/sessions/domain/class_plan.dart' show ClassAhead;
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/class_rows.dart';
import '../../features/sessions/presentation/session_room_hold_sheet.dart';
import '../../features/sessions/presentation/session_room_reserve_sheet.dart';
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../projects_calendar.dart';
import 'calendar_address.dart';
import 'class_draft.dart';
import 'class_editing.dart';
import 'class_edits.dart';
import 'class_entries.dart';
import 'class_filters.dart';
import 'class_reads.dart';
import 'class_words.dart';

/// What the rows chosen show: how it was read and is read again, its entries and their rows, and how a file is made of
/// it, null while there is nothing to hand out.
typedef _Shown = ({
  AsyncValue<Object?> read,
  List<BoardItem<ClassEntry>>? items,
  List<BoardResource> rows,
  VoidCallback again,
  VoidCallback? save,
});

class ClassesCalendar extends ConsumerStatefulWidget {
  const ClassesCalendar({
    required this.workspaceId,
    required this.controller,
    required this.board,
    required this.filter,
    required this.onFilter,
    super.key,
  });

  final String workspaceId;
  final BoardController controller;
  final BusinessBoard board;
  final ClassFilter filter;
  final ValueChanged<ClassFilter> onFilter;

  @override
  ConsumerState<ClassesCalendar> createState() => _ClassesCalendarState();
}

class _ClassesCalendarState extends ConsumerState<ClassesCalendar> {
  late final _editing = ClassEditing(ref, workspaceId: widget.workspaceId, reads: () => _reads, drawn: () => _drawn);
  late DrawnClasses _drawn;

  BoardController get _board => widget.controller;
  DateTime get _now => ref.read(clockProvider).now();
  ClassReads get _reads =>
      ClassReads(workspaceId: widget.workspaceId, weeks: _board.weeks, zone: widget.board.zone, now: _now);

  @override
  void dispose() {
    _editing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, plan = _reads.plan(ref.watch), projectsOffered = projectsOnCalendar.offered(ref);
    final rows = _rows(projects: projectsOffered), projects = rows == projectRows;
    _drawn = (plan: plan, rows: rows, usualMinutes: widget.board.options.newItemMinutes);
    final shown = projects ? _work() : _planned(plan, rows), ready = plan != null && plan.editable;
    final add = ready ? () => unawaited(_editing.add(_board.anchor)) : null;
    return Column(
      children: [
        Expanded(
          child: AppBoard<ClassEntry>(
            key: const ValueKey('classes-calendar'),
            controller: _board,
            read: shown.read,
            items: shown.items,
            onRetry: shown.again,
            zone: widget.board.zone,
            compact: widget.board.compact,
            options: widget.board.options.copyWith(creates: ready && !projects),
            hours: widget.board.hours,
            resourceHours: plan != null && rows == PlanColumnSource.practitioners.wire
                ? teacherHours(plan.ground.practitioners.map((it) => it.times), closures: widget.board.hours.closures)
                : const {},
            resources: shown.rows,
            editing: projects ? null : _editing.board,
            onOpen: (entry) => _open(entry.data),
            onNew: add,
            forms: BoardForm.values,
            rows: [
              ...classRowChoices(l10n),
              if (projectsOffered) (id: projectRows, label: l10n.boardRowsProject, sign: Icons.work_outline),
            ],
            filters: BoardFilterLine(
              inUse: choicesInUse(l10n, _choices(plan, widget.filter)),
              onChanged: widget.onFilter,
            ),
            tools: _tools(plan, onNew: add, onSave: shown.save),
          ),
        ),
        if (!projects)
          ClassDraftBar(
            changes: ready ? plan.draft?.changes.length ?? 0 : null,
            published: plan == null ? 0 : _publishedOn(plan),
            onReview: () => unawaited(_review(plan!)),
            onPublish: () => unawaited(_publishFromLine(plan!)),
          ),
      ],
    );
  }

  /// What the rows stand for; null where the board has none.
  String? _rows({required bool projects}) => switch (_board.form) {
    BoardForm.resources when projects && _board.rows == projectRows => projectRows,
    BoardForm.resources => PlanColumnSource.of(_board.rows).wire,
    _ => null,
  };

  /// The classes of [plan] in the [rows] of their rooms or teachers. A file of them says what members are told, which is
  /// what is published and nothing of the draft.
  _Shown _planned(ClassPlan? plan, String? rows) {
    final read = _reads.state(ref.watch);
    void again() => _reads.again(ref);
    if (plan == null) return (read: read, items: null, rows: const [], again: again, save: null);
    final entries = _entries(plan, rows), items = _classes(plan.ground.ahead, plan, entries);
    void save() => unawaited(
      _save(_classes([for (final it in plan.published) (session: it, position: null)], plan, entries), plan),
    );
    return (
      read: read,
      items: items,
      rows: [
        for (final row in entries.resources(plan.ground.ahead))
          // a class kept for somebody who leads it beside its teacher stands in the row of its teacher
          if (widget.filter.keepsRow(rows, row.id) || items.any((item) => item.placement.resourceId == row.id)) row,
      ],
      again: again,
      save: items.isEmpty ? null : save,
    );
  }

  /// The dated work of the projects, each in the row of its own.
  _Shown _work() {
    final weeks = _board.weeks, zone = widget.board.zone;
    final read = projectsOnCalendar.items(ref, zone.instantOf(weeks.first, 0), zone.instantOf(weeks.last + 1, 0));
    final work = read.value, items = work == null ? null : ClassEntries.work(work, zone);
    return (
      read: read,
      items: items,
      rows: work == null ? const [] : ClassEntries.projects(work),
      again: () => projectsOnCalendar.retry(ref),
      save: items == null || items.isEmpty ? null : () => unawaited(_save(items)),
    );
  }

  ClassEntries _entries(ClassPlan plan, String? rows) => ClassEntries(
    l10n: context.l10n,
    rows: rows,
    colour: widget.board.colour,
    rooms: plan.ground.rooms,
    practitioners: plan.ground.practitioners,
    now: _now,
    timetable: plan.ground.facts.entries,
    editable: plan.editable,
    onlineServices: onlineServiceIds(ref.watch(allServicesProvider).value ?? const []), // empty-ok: said once it is read
  );

  /// [classes] and what else takes a room, as far as the filter keeps them.
  List<BoardItem<ClassEntry>> _classes(List<ClassAhead> classes, ClassPlan plan, ClassEntries entries) {
    // a month has room for its classes, not for the rooms taken beside them
    final beside = _board.period != BoardPeriod.month;
    return [
      for (final entry in entries.of(
        ahead: classes,
        holds: beside ? plan.ground.holds : const [],
        booked: beside ? plan.ground.booked : const [],
      ))
        if (widget.filter.keeps(entry.data)) entry,
    ];
  }

  /// How many classes are published on the days shown: those that stand, not what the draft makes of them.
  int _publishedOn(ClassPlan plan) => plan.published
      .where((session) => !session.state.isOff && _board.range.contains(widget.board.zone.wallOf(session.startsAt).day))
      .length;

  List<BoardFilterChoice<ClassFilter>> _choices(ClassPlan? plan, ClassFilter filter) => classChoices(
    context.l10n,
    filter,
    services: {
      for (final (:session, position: _) in plan?.ground.ahead ?? const <ClassAhead>[])
        session.serviceId: session.serviceName,
    },
    practitioners: plan?.ground.practitioners ?? const [],
    rooms: plan?.ground.rooms ?? const [],
  );

  List<BoardTool> _tools(ClassPlan? plan, {required VoidCallback? onNew, required VoidCallback? onSave}) {
    final l10n = context.l10n, features = ref.watch(enabledFeaturesSyncProvider);
    return [
      BoardTool(
        toolKey: 'new',
        icon: Icons.add,
        label: l10n.sessionPlannerNew,
        onPressed: onNew,
        place: BoardToolPlace.primary,
      ),
      BoardTool(
        toolKey: 'filters',
        icon: Icons.filter_list,
        label: l10n.calendarFilters,
        onPressed: () => unawaited(
          openBoardFilters(
            context,
            filter: widget.filter,
            fields: choiceFields<ClassFilter>((filter) => _choices(plan, filter)),
            onChanged: widget.onFilter,
          ),
        ),
        place: BoardToolPlace.beside,
      ),
      if (ref.watch(mayReserveRoomsProvider))
        BoardTool(
          toolKey: 'reserve-room',
          icon: Icons.meeting_room_outlined,
          label: l10n.sessionRoomReserveAction,
          onPressed: () =>
              unawaited(RoomReserveSheet.open(context, ref, workspaceId: widget.workspaceId, day: _board.anchor.date)),
        ),
      BoardTool(
        toolKey: 'copy-week',
        icon: Icons.copy_all_outlined,
        label: l10n.sessionPlannerCopyWeek,
        onPressed: plan == null || !plan.editable ? null : () => unawaited(_copyWeek(plan)),
      ),
      BoardTool(
        toolKey: 'timetable',
        icon: Icons.view_week_outlined,
        label: l10n.sessionTimetableTitle,
        onPressed: () => unawaited(context.push(Routes.sessionTimetable)),
      ),
      if (ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewRoster))
        BoardTool(
          toolKey: 'roster',
          icon: Icons.fact_check_outlined,
          label: l10n.sessionRosterTitle,
          onPressed: () => unawaited(
            context.push(Uri(path: Routes.sessionRoster, queryParameters: {'day': _board.anchor.iso}).toString()),
          ),
        ),
      if (features.contains(WorkspaceFeature.calendarFileExport))
        BoardTool(
          toolKey: 'calendar-file',
          icon: Icons.download_outlined,
          label: l10n.meCalendarDownload,
          onPressed: onSave,
        ),
    ];
  }

  void _open(ClassEntry entry) {
    switch (entry) {
      case GivenClass(:final session):
        unawaited(_openClass(session));
      case HeldRoom(:final hold):
        unawaited(RoomHoldSheet.open(context, ref, workspaceId: widget.workspaceId, hold: hold));
      case TakenRoom(:final span):
        final day = widget.board.zone.wallOf(span.startsAt).day;
        context.go(CalendarAddress(tab: CalendarTab.places, day: day, period: BoardPeriod.day).location);
      case ProjectWork(item: CalendarItem(link: ProjectLink(:final id, :final milestones))):
        openRecordFrom(context, Routes.moneyProject(id, tab: milestones ? ProjectTab.milestones : ProjectTab.work));
      case ProjectWork(item: CalendarItem(link: MemberTimeLink())):
        unawaited(context.push(Routes.memberTime));
      case ProjectWork():
    }
  }

  /// The form of a class to come; one that began already leads to its people.
  Future<void> _openClass(PlannedSession session) async {
    final roster =
        session.state != PlannedSessionState.draft &&
        ref.read(myPermissionsProvider).contains(WorkspacePermission.viewRoster);
    if (await _editing.open(session, roster: roster) || !roster || !mounted) return;
    await context.push(Routes.sessionRosterOf(session.id));
  }

  Future<void> _review(ClassPlan plan) async {
    final act = await reviewClassDraft(
      context,
      workspaceId: widget.workspaceId,
      words: ClassWords.at(context, plan.ground.facts),
      published: plan.published,
      facts: plan.ground.facts,
    );
    // the draft as the review left it
    final now = _drawn.plan, changes = now?.draft?.changes ?? const <PlanChange>[];
    if (act == null || !mounted || now == null || changes.isEmpty) return;
    switch (act) {
      case DraftAct.publish:
        await _publish(now);
      case DraftAct.discard:
        await discardClassDraft(context, ref, widget.workspaceId, changes);
    }
  }

  /// Publish on the line of the draft, which has no room to say that a class of today stays as it is: the review does.
  Future<void> _publishFromLine(ClassPlan plan) async {
    final changes = plan.draft?.changes ?? const <PlanChange>[];
    final stays = await leavesClassesOfToday(ref, widget.workspaceId, changes, plan.ground.facts);
    if (!mounted) return;
    await (stays ? _review(plan) : _publish(plan));
  }

  Future<void> _publish(ClassPlan plan) async {
    final draft = plan.draft;
    if (draft == null || draft.changes.isEmpty) return;
    final published = await ClassEdits.publish(
      context,
      ref,
      widget.workspaceId,
      draft,
      ClassWords.at(context, plan.ground.facts),
    );
    // members were told: from here a class is changed anew, not taken back
    if (published && mounted) _editing.board.session.forget();
  }

  Future<void> _copyWeek(ClassPlan plan) {
    final zone = widget.board.zone, first = _board.anchor.startOfWeek(_board.firstWeekday);
    return copyClassWeek(context, ref, widget.workspaceId, (
      from: zone.instantOf(first - DateTime.daysPerWeek, 0),
      to: zone.instantOf(first, 0),
      entries: plan.ground.facts.entries.values.toList(),
      wall: (dateOf: zone.calendar.dateOf, minuteOf: (instant) => zone.wallOf(instant).minute),
    ));
  }

  /// Hands [entries], those of the days shown, out as a calendar file.
  Future<void> _save(List<BoardItem<ClassEntry>> entries, [ClassPlan? plan]) {
    final workspaceId = widget.workspaceId;
    String roomOf(String? id) => plan?.ground.rooms.where((room) => room.id == id).firstOrNull?.name ?? '';
    final events = eventsOf(
      entries,
      days: _board.range,
      zone: widget.board.zone,
      uid: (entry) => switch (entry.data) {
        GivenClass(:final session) => classUid(workspaceId, session.id),
        ProjectWork(:final item) => calendarUid('deskilo-calendar␟${item.kind.wire}␟${item.id}'),
        HeldRoom() || TakenRoom() => calendarUid('deskilo-room␟$workspaceId␟${entry.id}'),
      },
      place: (entry) => switch (entry.data) {
        GivenClass(:final session) => roomOf(session.roomId),
        HeldRoom(:final hold) => hold.room,
        TakenRoom(:final span) => roomOf(span.roomId),
        ProjectWork() => '',
      },
    );
    return saveBoardFile(
      context,
      ref,
      events: events,
      from: _board.range.first,
      name: ref.read(currentWorkspaceProvider).value?.name ?? '',
    );
  }
}
