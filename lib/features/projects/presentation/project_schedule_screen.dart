// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The schedule of one project (`/money/projects/:id/schedule`): its tasks on their days, what waits for what, the
// milestones, the path that decides the end, and whether the last day of the project is kept. A task is carried, pulled and
// linked on the chart or changed in its form; both are taken back the same way. Work is done on the days the business is
// open, so a closure moves the plan by itself.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/calendar/calendar_uid.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart' show openRecordFrom;
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../core/shortcuts/shortcut_scope.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/app_board_scope.dart';
import '../../../core/ui/board/board_file.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/board/board_zones.dart' show BoardDay;
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/presentation/business_board.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/schedule_circle_refusal.dart';
import '../domain/project_schedule.dart';
import '../providers/project_schedule_providers.dart';
import 'project_schedule_task.dart';

/// The schedule of the project [projectId] of the current workspace.
class ProjectScheduleScreen extends ConsumerStatefulWidget {
  const ProjectScheduleScreen({required this.projectId, super.key});

  final String projectId;

  @override
  ConsumerState<ProjectScheduleScreen> createState() => _ProjectScheduleScreenState();
}

/// Holds the chart's place, its way of changing things and what was drawn last.
class _ProjectScheduleScreenState extends ConsumerState<ProjectScheduleScreen> {
  BoardController? _controller;

  /// Each change is made on the schedule the one before it left.
  late final _editing = BoardEditing<ScheduleTask>(
    apply: inTurn(_change),
    rules: [withinRights, noCircle(() => _drawn!.draft)],
  );

  /// What takes a change made here back, by the change of the chart that asks for it: the task and its links as they were,
  /// which no bar says.
  final _ways = Expando<ScheduleChange>();

  /// Lets several changes of one task be taken back one after the other.
  final _standing = ScheduleWays();

  /// What the chart shows: the same draft for as long as nothing else was read.
  ({ProjectSchedule schedule, BusinessBoard board, PlanDraft draft})? _drawn;

  /// The schedule this page shows; null until the workspace is known.
  ProjectScheduleKey? get _key => switch (ref.read(currentWorkspaceProvider).value?.id) {
    final workspace? => (workspaceId: workspace, project: widget.projectId),
    null => null,
  };

  @override
  void dispose() {
    _controller?.dispose();
    _editing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, board = businessBoardOf(ref);
    final workspace = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspace == null || board == null) {
      return Scaffold(
        appBar: pageBar(context, title: l10n.projectScheduleTitle),
        body: const LoadingView(),
      );
    }
    final key = (workspaceId: workspace, project: widget.projectId);
    final read = ref.watch(projectScheduleProvider(key)), schedule = read.value;
    return ShortcutScope(
      handlers: {
        if (schedule != null) AppShortcutId.newRecord: () => _open(null),
        AppShortcutId.undo: _editing.session.undo,
        AppShortcutId.redo: _editing.session.redo,
      },
      child: Scaffold(
        appBar: pageBar(
          context,
          title: schedule?.title ?? l10n.projectScheduleTitle,
          actions: [
            BoardTools(
              room: WindowClass.of(context).atLeast(WindowClass.medium) ? ToolbarRoom.names : ToolbarRoom.signs,
              tools: [
                BoardTool(
                  toolKey: 'new',
                  icon: Icons.add,
                  label: l10n.projectScheduleNewTask,
                  onPressed: schedule == null ? null : () => _open(null),
                  place: BoardToolPlace.primary,
                ),
                BoardTool(
                  toolKey: 'calendar-file',
                  icon: Icons.download_outlined,
                  label: l10n.meCalendarDownload,
                  onPressed: schedule == null || schedule.tasks.isEmpty ? null : () => unawaited(_save(key)),
                ),
              ],
            ),
          ],
        ),
        body: AsyncReadBody<ProjectSchedule>(
          value: read,
          onRetry: () => ref.invalidate(projectScheduleProvider(key)),
          data: (schedule) => _underMilestones(
            schedule,
            schedule.tasks.isEmpty
                ? EmptyState(
                    key: const ValueKey('project-schedule-none'),
                    icon: Icons.view_timeline_outlined,
                    title: l10n.projectScheduleNone,
                  )
                : _chart(schedule, board),
          ),
        ),
      ),
    );
  }

  /// The plan of [schedule] over the opening days of [board], drawn on the same draft until something else was read.
  Widget _chart(ProjectSchedule schedule, BusinessBoard board) {
    if (!identical(schedule, _drawn?.schedule) || !identical(board.zone.calendar, _drawn?.board.zone.calendar)) {
      _drawn = (schedule: schedule, board: board, draft: schedule.draft(board.hours.isOpenOn));
    }
    final controller = _controller ??= BoardController(
      anchor: schedule.starts,
      form: WindowClass.of(context).atLeast(WindowClass.medium) ? BoardForm.resources : BoardForm.list,
      firstWeekday: board.options.firstWeekday,
    );
    return AppBoardScope(
      zone: board.zone,
      compact: board.compact,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: _chartWithNotice(schedule, PlanChart<ScheduleTask>(
          key: const ValueKey('project-schedule-chart'),
          controller: controller,
          draft: _drawn!.draft,
          rows: [for (final task in schedule.byPhase) BoardResource(id: task.id, title: task.title, group: task.phase)],
          itemOf: (id, placement) => _item(schedule.task(id)!, placement),
          deadline: schedule.ends,
          promised: {for (final task in schedule.tasks) task.id: ?task.promised},
          marks: [
            for (final m in schedule.milestones)
              if (m.due case final due?) PlanMark(Day.fromDate(DateTime.parse(due)), m.title),
          ],
          editing: _editing,
          onOpen: _open,
        )),
      ),
    );
  }

  /// [chart], and over it the word that some links of [schedule] are not counted, where there are such.
  Widget _chartWithNotice(ProjectSchedule schedule, Widget chart) => schedule.linksUnread
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, bottom: AppSpacing.sm),
              child: Text(context.l10n.projectScheduleLinksUnread, key: const ValueKey('project-schedule-links-unread')),
            ),
            Expanded(child: chart),
          ],
        )
      : chart;

  /// [body], and over it the project's milestones with their days, where it has some: the chart marks the days, here they
  /// have their names. Each leads to the milestones on the project's page.
  Widget _underMilestones(ProjectSchedule schedule, Widget body) {
    final dated = [for (final m in schedule.milestones) if (m.due != null) m];
    if (dated.isEmpty) return body;
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EdgeFadeScroll(
          key: const ValueKey('project-schedule-milestones'),
          padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, top: AppSpacing.sm),
          child: Row(
            children: [
              for (final m in dated)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: ActionChip(
                    key: ValueKey('project-schedule-milestone-${m.id}'),
                    label: Text([format.isoDay(m.due!), m.title].join(' · ')),
                    onPressed: () =>
                        openRecordFrom(context, Routes.moneyProject(widget.projectId, tab: ProjectTab.milestones)),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  /// A finished task stays on the days it took; it is changed in its form.
  static BoardItem<ScheduleTask> _item(ScheduleTask task, Placement placement, {String detail = ''}) => BoardItem(
    id: task.id,
    title: task.title,
    placement: placement,
    data: task,
    detail: detail,
    tone: task.phase,
    acts: task.done != null
        ? const {ItemAct.remove}
        : {ItemAct.move, ItemAct.reassign, ItemAct.remove, if (!task.isMilestone) ItemAct.resize},
  );

  /// Files what a hand did on the chart, or takes one such change back.
  Future<ChangeResult<ScheduleTask>> _change(BoardChange<ScheduleTask> change) async {
    // read anew: the change before this one was answered after the chart was drawn
    final schedule = mounted ? ref.read(projectScheduleProvider(_key!)).value : null, board = _drawn?.board;
    if (schedule == null || board == null) return const Declined();
    final way = _ways[change];
    final asked = way != null
        ? _standing.current(way)
        : switch (schedule.task(change.item!.id)) {
            // somebody took it out meanwhile, as the chart now shows
            null => null,
            _ => schedule.changeOf(schedule.draft(board.hours.isOpenOn).editFor(change, board.zone)),
          };
    if (asked == null) return const Declined();
    final (:back, :refused) = await _file(ref, _key!, asked);
    if (back != null) _standing.filed(asked, back, step: way != null);
    return back == null ? Refused(words: refused) : Applied(undo: _wayBack(change.inverse, back));
  }

  /// [undo], remembered as asking for [back].
  BoardChange<ScheduleTask> _wayBack(BoardChange<ScheduleTask> undo, ScheduleChange back) {
    _ways[undo] = back;
    return undo;
  }

  /// Files [change] and waits until the schedule is read again, after a refusal too: another person's change is why. Answers
  /// what takes it back, or why it was refused. [ref] is of whatever the change was made in: the page, or the form over it.
  static Future<({ScheduleChange? back, String? refused})> _file(
    WidgetRef ref,
    ProjectScheduleKey key,
    ScheduleChange change,
  ) async {
    final l10n = ref.context.l10n;
    final filed = await ref
        .read(projectScheduleActionsProvider)
        .file(
          key.workspaceId,
          key.project,
          change,
          words: (error) => closesCircle(error)
              ? l10n.boardCircle
              : knownRefusalText(l10n, error) ?? causeUnknown(l10n, l10n.projectsChangeRefused),
        );
    if (ref.context.mounted) await savedTo(ref, const ['project_tasks', 'project_task_links']);
    return filed;
  }

  /// The form of the task [item], or of a new one.
  void _open(BoardItem<ScheduleTask>? item) {
    final key = _key!, schedule = ref.read(projectScheduleProvider(key)).value;
    if (schedule == null) return;
    unawaited(
      openScheduleTask(
        context,
        schedule: schedule,
        task: item == null ? null : schedule.withLinks(item.id),
        file: (ref, change) async {
          final (:back, :refused) = await _file(ref, key, change);
          if (back != null && mounted) _editing.session.made(_wayBack(_undoOf(change, schedule), back));
          return refused;
        },
        onRemove: item == null
            ? null
            : () {
                if (mounted) unawaited(_editing.session.remove(item));
              },
      ),
    );
  }

  /// The change of the chart that takes back [change], filed in the form over [schedule]. All the chart needs to know is
  /// which task it was, and whether there was one before and is one now: its days come out of the plan.
  BoardChange<ScheduleTask> _undoOf(ScheduleChange change, ProjectSchedule schedule) {
    final task = change.after!.task, first = _drawn?.board.zone.instantOf(schedule.starts, 0) ?? schedule.starts.date;
    final stands = Placement(start: first, end: first, resourceId: task.id, allDay: true);
    return BoardChange(item: _item(task, stands), before: stands, after: change.before == null ? null : stands);
  }

  /// Every task and milestone on the days the plan gives it, for the calendar of whoever works on it.
  Future<void> _save(ProjectScheduleKey key) async {
    final drawn = _drawn, plan = drawn?.draft.calculate();
    if (drawn == null || plan is! Plan) return;
    final (:schedule, :board, draft: _) = drawn;
    final numbers = plan.tasks.values.expand((task) => [task.start.number, task.finish.number]).toList()..sort();
    final days = DayRange(Day(numbers.first), Day(numbers.last));
    final events = eventsOf(
      [
        for (final task in schedule.tasks)
          _item(
            task,
            plan.tasks[task.id]!.placement(board.zone),
            // among everything else in a calendar a task says which project it belongs to
            detail: [schedule.title, if (task.phase.isNotEmpty) task.phase].join('\n'),
          ),
      ],
      days: days,
      zone: board.zone,
      uid: (item) => calendarUid('deskilo-task␟${key.workspaceId}␟${item.id}'),
    );
    await saveBoardFile(context, ref, events: events, from: days.first, name: schedule.title);
  }
}
