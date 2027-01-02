// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timetable as a week that stands for every week: each weekly class at its hour by day, by room or by teacher, or as a
// list. A class carried elsewhere or made longer is saved at once, and Undo takes it back; free time drawn or tapped opens
// the form of a new class there. What is no longer given is kept aside, to be brought back.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/app_format.dart' show DateShape;
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/task_choice.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/board/app_board.dart';
import '../../../core/ui/board/board_preferences.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/board/board_words.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../workspace/presentation/business_board.dart';
import '../domain/session_plan.dart' show PlanColumnSource;
import '../domain/session_timetable.dart' show TimetableEntryDraft;
import '../domain/weekly_pattern.dart';
import '../providers/session_providers.dart';
import 'class_rows.dart';
import 'class_verdicts.dart';
import 'session_timetable_editor.dart';
import 'session_timetable_fields.dart' show timetableDayStart;

/// A week that stands for every week, in the words of the timetable.
class _TimetableWords extends EveryWeekWords {
  const _TimetableWords(super.l10n, super.format, super.dates);

  static BoardWords of(BuildContext context) =>
      _TimetableWords(context.l10n, appFormatOf(context), MaterialLocalizations.of(context));

  @override
  String get nothing => l10n.sessionTimetableEmpty;

  @override
  String told(ChangeKind kind, String where) =>
      kind == ChangeKind.remove ? l10n.sessionRetiredSection : super.told(kind, where);
}

class SessionTimetableBoard extends ConsumerStatefulWidget {
  const SessionTimetableBoard({required this.workspaceId, required this.board, super.key});

  final String workspaceId;
  final BusinessBoard board;

  @override
  ConsumerState<SessionTimetableBoard> createState() => _SessionTimetableBoardState();
}

class _SessionTimetableBoardState extends ConsumerState<SessionTimetableBoard> {
  static const _clock = UtcZone();

  late final _controller = BoardController.everyWeek(period: _first(), firstWeekday: widget.board.options.firstWeekday)
    ..addListener(() => setState(() {}));
  late final _editing = BoardEditing<TimetableEntry>(apply: _apply, rules: [withinRights, _judge]);

  /// For each step back the board keeps: the class as it will be, and as it stands before that step.
  final _steps = Expando<({TimetableEntryDraft to, TimetableEntryDraft from})>();

  /// The revision each class was left with by this page.
  final _left = <String, int>{};

  /// What the board draws, which a hand is judged by.
  Timetable? _drawn;

  PlanColumnSource? get _rows => _controller.form == BoardForm.resources ? PlanColumnSource.of(_controller.rows) : null;

  DateTime get _today => businessDayOf(ref.read(businessCalendarProvider), ref.read(clockProvider).now());

  /// The days the business is closed, which put off the end of a course.
  Set<DateTime> get _closed => {for (final closure in widget.board.zone.calendar.closures) closure.day};

  Day _dayOf(int weekday) => _controller.weeks.days.firstWhere((day) => day.weekday == weekday);

  String _date(DateTime day) => appFormatOf(context).dates(DateShape.date).format(day);

  /// The view the business chose; a week that stands for every week has no month.
  BoardPeriod _first() {
    final wide = WindowClass.of(context).atLeast(WindowClass.expanded);
    final first = ref.read(boardPreferencesProvider).first(wide: wide);
    return first == BoardPeriod.month ? BoardPeriod.week : first;
  }

  @override
  void dispose() {
    _editing.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, today = _today;
    final (:read, :timetable) = ref.watch(timetableProvider(widget.workspaceId));
    _drawn = timetable;
    final entries = [
      for (final entry in timetable?.entries ?? const <TimetableEntry>[])
        if (entry.isWeekly) entry,
    ];
    final closed = _closed;
    final given = [
      for (final entry in entries)
        if (!entry.isOverOn(today, closed: closed)) entry,
    ];
    final rows = _rows;
    return AppBoard<TimetableEntry>(
      key: const ValueKey('session-timetable-board'),
      controller: _controller,
      read: read,
      items: timetable == null ? null : [for (final entry in given) _item(timetable, entry, today)],
      onRetry: () => retryTimetable(ref, widget.workspaceId),
      zone: _clock,
      words: _TimetableWords.of,
      compact: widget.board.compact,
      options: widget.board.options,
      hours: widget.board.hours,
      resources: rows == null || timetable == null
          ? const []
          : classRows(
              l10n,
              rows,
              rooms: timetable.rooms,
              practitioners: timetable.practitioners,
              named: [
                for (final entry in given) classRowOf(
                    rows,
                    roomId: entry.roomId,
                    online: timetable.onlineServices.contains(entry.serviceId),
                    practitionerId: entry.practitionerId,
                  ),
              ],
            ),
      resourceHours: rows == PlanColumnSource.practitioners && timetable != null
          // the timetable is a week without dates: a dated exception has no place in it
          ? teacherHours([for (final p in timetable.practitioners) (id: p.id, hours: p.hours, exceptions: const [])])
          : const {},
      editing: _editing,
      onOpen: (item) => unawaited(TimetableEditor.open(context, ref, widget.workspaceId, item.data)),
      onNew: () => unawaited(_add()),
      action: (context, item) => IconButton(
        key: ValueKey('session-timetable-retire-${item.id}'),
        tooltip: l10n.sessionActOn(l10n.sessionRetire, _words(timetable!, item.data, titled: true)),
        icon: const Icon(Icons.archive_outlined),
        onPressed: () => unawaited(_editing.session.remove(item)),
      ),
      periods: const [BoardPeriod.day, BoardPeriod.threeDays, BoardPeriod.week],
      forms: BoardForm.values,
      rows: classRowChoices(l10n),
      filters: _Facts(workspaceId: widget.workspaceId, isEmpty: timetable != null && given.isEmpty),
      tools: [
        BoardTool(
          toolKey: 'new',
          icon: Icons.add,
          label: l10n.sessionTimetableAdd,
          onPressed: () => unawaited(_add()),
          place: BoardToolPlace.primary,
        ),
        if (given.length < entries.length)
          BoardTool(
            toolKey: 'former',
            icon: Icons.inventory_2_outlined,
            label: l10n.sessionRetiredSection,
            onPressed: () => unawaited(_openFormer()),
          ),
      ],
    );
  }

  String _leaders(Timetable timetable, TimetableEntry entry, [PlanColumnSource? rows]) => classLeaders(
    context.l10n,
    rows,
    practitioners: timetable.practitioners,
    leaders: entry.leaders,
    practitionerId: entry.practitionerId,
  );

  BoardItem<TimetableEntry> _item(Timetable timetable, TimetableEntry entry, DateTime today) {
    final l10n = context.l10n, rows = _rows, day = _dayOf(entry.weekday);
    final online = timetable.onlineServices.contains(entry.serviceId);
    return BoardItem(
      id: entry.id,
      title: timetable.service(entry.serviceId),
      detail: [
        entry.course?.title ?? '',
        _leaders(timetable, entry, rows),
        if (rows != PlanColumnSource.rooms)
          if (entry.roomId == null) withoutRoomText(l10n, online: online) else timetable.room(entry.roomId)?.name ?? '',
        l10n.sessionTimetablePlaces(entry.capacity),
        if (entry.validFrom.isAfter(today)) l10n.classFrom(_date(entry.validFrom)),
        if (entry.lastDay(closed: _closed) case final until?) l10n.scheduleUntil(_date(until)),
      ].where((part) => part.isNotEmpty).join(' · '),
      placement: Placement(
        start: _clock.instantOf(day, entry.startMinute),
        end: _clock.instantOf(day, entry.startMinute + entry.durationMinutes),
        resourceId: classRowOf(rows, roomId: entry.roomId, online: online, practitionerId: entry.practitionerId),
      ),
      data: entry,
      tone: classTone(
        widget.board.colour,
        serviceId: entry.serviceId,
        practitionerId: entry.practitionerId,
        roomId: entry.roomId,
        online: online,
      ),
      acts: {
        ItemAct.move,
        ItemAct.resize,
        ItemAct.remove,
        // a class given online has no room to be carried to
        if (entry.roomId != null || !online || rows != PlanColumnSource.rooms) ItemAct.reassign,
      },
    );
  }

  /// [draft] put down at [after] on the board.
  TimetableEntryDraft _at(TimetableEntryDraft draft, Placement after) {
    final wall = _clock.wallOf(after.start), row = after.resourceId, rows = _rows;
    return draft.copyWith(
      slot: (
        weekday: wall.day.weekday,
        startMinute: wall.minute,
        durationMinutes: after.length.inMinutes,
        practitionerId: row != null && rows == PlanColumnSource.practitioners ? row : draft.practitionerId,
        roomId: rows == PlanColumnSource.rooms && isRoomRow(row) ? row : draft.roomId,
      ),
    );
  }

  Verdict _judge(BoardChange<TimetableEntry> change, BoardFacts<TimetableEntry> facts) {
    final entry = change.item?.data, after = change.after, timetable = _drawn;
    if (entry == null || after == null || timetable == null) return const Fits();
    final l10n = context.l10n, carried = change.changesResource;
    if (carried && _rows == PlanColumnSource.rooms && !isRoomRow(after.resourceId)) return Blocks(BoardIssue.other, l10n.sessionTimetableChooseRoom);
    final draft = _at(entry.draft, after), teacher = timetable.teacher(draft.practitionerId);
    final service = timetable.service(draft.serviceId);
    if (entryInTheWay(draft, timetable.entries, id: entry.id, today: _today, closed: _closed) case final other?) {
      final name = timetable.service(other.serviceId);
      // a class of a single date is not on the board: its date says where to look
      return Blocks(
        BoardIssue.taken,
        other.isWeekly ? name : l10n.sessionTimetableRefusedOn(name, _date(other.validFrom)),
      );
    }
    final unfit = carried
        ? judgeRoom(l10n, timetable.room(draft.roomId), capacity: draft.capacity, once: false) ??
              judgeTeacher(l10n, teacher, serviceId: draft.serviceId, service: service)
        : null;
    return unfit ??
        judgeHours(
          l10n,
          teacher,
          weekday: draft.weekday,
          startMinute: draft.startMinute,
          minutes: draft.durationMinutes,
        ) ??
        const Fits();
  }

  /// What a hand did is saved at once. A step back puts back the whole class as it was, whatever the rows stand for by
  /// then, with everybody who led it, and only over what this page left: somebody else's change in between is not
  /// overwritten.
  Future<ChangeResult<TimetableEntry>> _apply(BoardChange<TimetableEntry> change) async {
    final item = change.item;
    if (item == null) return await _new(change.after!) ? const Applied() : const Declined();
    final entry = item.data, step = _steps[change], after = change.after, left = _left[entry.id] ?? 0;
    final to = step?.to ?? (after == null ? entry.draft.retiredAs(retired: true) : _at(entry.draft, after));
    final from =
        step?.from ??
        (to.practitionerId == entry.practitionerId
            ? entry.draft
            : await ref.read(sessionTimetableCommandsProvider).asLed(widget.workspaceId, entry));
    if (!mounted) return const Declined();
    if (from == null) return Refused(words: context.l10n.sessionSaveFailed);
    final (:saved, :refusal) = await TimetableEditor.change(
      context,
      ref,
      widget.workspaceId,
      entry.id,
      to,
      revision: step == null ? math.max(entry.revision, left) : left,
    );
    if (saved == null) return Refused(words: refusal);
    _left[entry.id] = saved.revision;
    final undo = change.inverse;
    _steps[undo] = (to: from, from: to);
    return Applied(undo: undo);
  }

  /// The form of a new class where free time was drawn; a tap leaves its length to the class that is chosen.
  Future<bool> _new(Placement at) {
    final wall = _clock.wallOf(at.start), row = at.resourceId, minutes = at.length.inMinutes, rows = _rows;
    return TimetableEditor.open(
      context,
      ref,
      widget.workspaceId,
      null,
      at: (
        weekday: wall.day.weekday,
        startMinute: wall.minute,
        minutes: minutes == widget.board.options.newItemMinutes ? null : minutes,
        roomId: rows == PlanColumnSource.rooms && isRoomRow(row) ? row : null,
        practitionerId: rows == PlanColumnSource.practitioners ? row : null,
      ),
    );
  }

  /// A new class by its button: where one day is shown, on that day after its last class.
  Future<bool> _add() {
    final weekday = _controller.anchor.weekday;
    if (_controller.period != BoardPeriod.day) return TimetableEditor.open(context, ref, widget.workspaceId, null);
    final ends = [
      for (final entry in _drawn?.entries ?? const <TimetableEntry>[])
        if (entry.isWeekly && !entry.isOverOn(_today, closed: _closed) && entry.weekday == weekday)
          entry.startMinute + entry.durationMinutes,
    ];
    final next = ends.isEmpty ? timetableDayStart(ref) : ends.reduce(math.max) % minutesPerDay;
    return TimetableEditor.open(
      context,
      ref,
      widget.workspaceId,
      null,
      at: (weekday: weekday, startMinute: next, minutes: null, roomId: null, practitionerId: null),
    );
  }

  /// When [entry] is given, by whom and where; [titled] with what it is, for whoever does not see it.
  String _words(Timetable timetable, TimetableEntry entry, {bool titled = false}) {
    final words = _TimetableWords.of(context);
    return [
      if (titled) timetable.service(entry.serviceId),
      entry.course?.title ?? '',
      words.day(_dayOf(entry.weekday)),
      words.times((from: entry.startMinute, to: entry.startMinute + entry.durationMinutes)),
      _leaders(timetable, entry),
      timetable.room(entry.roomId)?.name ?? '',
      if (entry.lastDay(closed: _closed) case final until?) context.l10n.scheduleUntil(_date(until)),
    ].where((part) => part.isNotEmpty).join(', ');
  }

  /// The classes no longer given: one that was retired is brought back, one that ended is opened.
  Future<void> _openFormer() async {
    final open = await showTask<TimetableEntry>(
      context,
      size: TaskSize.short,
      builder: (_) => _Former(
        workspaceId: widget.workspaceId,
        isOver: (entry) => entry.isWeekly && entry.isOverOn(_today, closed: _closed),
        words: _words,
      ),
    );
    if (open != null && mounted) await TimetableEditor.open(context, ref, widget.workspaceId, open);
  }
}

/// What decides which dates the timetable makes, each one tap from being changed: how many weeks ahead, and the days on
/// which the business is closed.
class _Facts extends ConsumerWidget {
  const _Facts({required this.workspaceId, required this.isEmpty});

  final String workspaceId;
  final bool isEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, weeks = ref.watch(sessionWeeksAheadProvider(workspaceId)).value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EdgeFadeScroll(
          padding: AppSpacing.lgH,
          child: Row(
            children: [
              if (weeks != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: ActionChip(
                    key: const ValueKey('session-timetable-weeks'),
                    avatar: const Icon(Icons.event_repeat_outlined),
                    label: Text(l10n.sessionTimetableWeeksAhead(weeks)),
                    onPressed: () => unawaited(TimetableEditor.openWeeks(context, ref, workspaceId, weeks)),
                  ),
                ),
              ActionChip(
                key: const ValueKey('session-timetable-closures'),
                avatar: const Icon(Icons.event_busy_outlined),
                label: Text(l10n.availabilityClosureDays),
                onPressed: () => unawaited(context.push(Routes.openingDays)),
              ),
            ],
          ),
        ),
        if (isEmpty)
          Padding(
            padding: AppSpacing.lgH,
            child: Text(l10n.sessionTimetableEmpty, key: const ValueKey('session-timetable-none')),
          ),
      ],
    );
  }
}

class _Former extends ConsumerWidget {
  const _Former({required this.workspaceId, required this.isOver, required this.words});

  final String workspaceId;
  final bool Function(TimetableEntry entry) isOver;
  final String Function(Timetable timetable, TimetableEntry entry, {bool titled}) words;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, timetable = ref.watch(timetableProvider(workspaceId)).timetable;
    return TaskChoice(
      title: l10n.sessionRetiredSection,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (timetable != null)
            for (final entry in timetable.entries)
              if (isOver(entry))
                ListTile(
                  key: ValueKey('session-timetable-former-${entry.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(timetable.service(entry.serviceId)),
                  subtitle: Text(words(timetable, entry)),
                  onTap: () => Navigator.of(context).pop(entry),
                  trailing: entry.retired
                      ? IconButton(
                          key: ValueKey('session-timetable-restore-${entry.id}'),
                          tooltip: l10n.sessionActOn(l10n.sessionRestore, words(timetable, entry, titled: true)),
                          icon: const Icon(Icons.unarchive_outlined),
                          onPressed: () => unawaited(_bringBack(context, ref, entry)),
                        )
                      : null,
                ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('session-timetable-former-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }

  Future<void> _bringBack(BuildContext context, WidgetRef ref, TimetableEntry entry) async {
    final (saved: _, :refusal) = await TimetableEditor.change(
      context,
      ref,
      workspaceId,
      entry.id,
      entry.draft.retiredAs(retired: false),
      revision: entry.revision,
    );
    if (refusal != null && context.mounted) AppSnack.error(context, refusal);
  }
}
