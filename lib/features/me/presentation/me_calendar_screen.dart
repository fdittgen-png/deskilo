// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: every date of every business they are connected to, on the calendar the
// businesses use (the shared view bar, week strip and month grid). Each date names its business, in that business's
// colour; the person narrows by business and by group. A date of a business where they are a member opens that business;
// a document a business sent them opens as they received it. A meeting (#4735 M3) is the person's own, of no business:
// they set one from here, and open one to answer it, change it or call it off. From the expanded window class it is the desk's calendar
// (desk/me_calendar_desk.dart): the week, the month or the agenda across the monitor, the date picked beside it.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../core/shortcuts/shortcut_scope.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/personal_day.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../core/ui/calendar/calendar_month_grid.dart';
import '../../../core/ui/calendar/calendar_view.dart';
import '../../../core/ui/calendar/calendar_view_bar.dart';
import '../../../core/ui/calendar/calendar_week_strip.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_calendar.dart';
import '../domain/me_calendar_feed.dart';
import '../domain/me_functions.dart';
import '../providers/me_calendar_providers.dart';
import 'desk/me_calendar_desk.dart';
import 'kit/me_source_chip.dart';
import 'kit/me_tokens.dart';
import 'me_calendar_feed_sheet.dart';
import 'me_calendar_style.dart';
import 'me_meeting_form.dart';
import 'me_meeting_sheet.dart';

/// Opens the business [businessId] the person is a member of.
typedef OpenMeBusiness = Future<void> Function(BuildContext context, WidgetRef ref, String businessId);

class MeCalendarScreen extends ConsumerStatefulWidget {
  const MeCalendarScreen({super.key, required this.openBusiness});

  final OpenMeBusiness openBusiness;

  @override
  ConsumerState<MeCalendarScreen> createState() => _MeCalendarScreenState();
}

class _MeCalendarScreenState extends ConsumerState<MeCalendarScreen> {
  CalendarSelection? _selection;
  DateTime? _day;
  String? _business;
  CalendarGroup? _group;

  /// At the desk: the key of the date shown beside the calendar (null: the day's dates).
  String? _picked;

  CalendarSelection _current(DateTime today) =>
      _selection ??= CalendarSelection(view: CalendarView.week, anchor: today, firstWeekday: weekStartOf(personalFormatOf(context)));

  MeCalendarPeriod _period(CalendarSelection s) => switch (s.view) {
    CalendarView.month => (from: s.monthStart, to: s.monthEnd),
    _ => (from: s.from, to: s.to),
  };

  /// The calendar moved to [d] (today, or a day picked on the month), and [d] the day shown.
  void _jump(CalendarSelection s, DateTime d) => setState(() {
    _selection = CalendarSelection(view: s.view, anchor: d, firstWeekday: s.firstWeekday);
    _day = d;
    _picked = null;
  });

  void _today(CalendarSelection s, DateTime today) => _jump(s, today);

  void _filter(String? business, CalendarGroup? group) => setState(() {
    _business = business;
    _group = group;
  });

  void _select(CalendarSelection next) => setState(() => _selection = next);

  /// A day picked: its dates are shown, no longer a date of another day.
  void _pickDay(DateTime d) => setState(() {
    _day = d;
    _picked = null;
  });

  @override
  Widget build(BuildContext context) {
    final today = personalDateOf(ref.watch(clockProvider).now());
    final s = _current(today);
    final day = _day ?? today;
    // #4758 -- meetings and the calendar's export show unless the person hid them
    final meetings = ref.watch(meFunctionShownProvider(MeFunction.meetings));
    final feed = ref.watch(meFunctionShownProvider(MeFunction.calendarFeed));
    final read = ref.watch(meCalendarProvider(_period(s))).whenData(
      (items) => meetings ? items : [for (final i in items) if (i.kind != MeCalendarKind.meeting) i],
    );
    void retry() => ref.invalidate(meCalendarProvider(_period(s)));
    return Scaffold(
      appBar: AppBar(
        leading: PageBackButton.fallback(context),
        title: Text(context.l10n.meCalendarTitle),
        actions: [
          if (meetings)
          IconButton(
            key: const ValueKey('me-calendar-new-meeting'),
            tooltip: context.l10n.meMeetingNew,
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => unawaited(_newMeeting(day)),
          ),
          if (feed)
          IconButton(
            key: const ValueKey('me-calendar-download'),
            tooltip: context.l10n.meCalendarDownload,
            icon: const Icon(Icons.download_outlined),
            onPressed: read.value == null ? null : () => _save(read.value!, today),
          ),
          if (feed)
          IconButton(
            key: const ValueKey('me-calendar-subscribe'),
            tooltip: context.l10n.meCalendarSubscribe,
            icon: const Icon(Icons.event_repeat_outlined),
            onPressed: () => showMeCalendarFeedSheet(context),
          ),
        ],
      ),
      body: WindowClass.of(context).atLeast(WindowClass.expanded)
          ? _desk(s, today, day, read, retry, meetings: meetings)
          : _phone(s, today, day, read, retry),
    );
  }

  Widget _phone(CalendarSelection s, DateTime today, DateTime day, AsyncValue<List<MeCalendarItem>> read, VoidCallback retry) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CalendarViewBar(
            view: s.view,
            onView: (v) => _select(s.withView(v)),
            onToday: () => _today(s, today),
          ),
          _PeriodArrows(onStep: (n) => _select(s.shifted(n))),
          Expanded(
            child: AsyncReadBody<List<MeCalendarItem>>(
              value: read,
              onRetry: retry,
              data: (items) => _MeCalendarBody(
                selection: s,
                today: today,
                day: day,
                items: items,
                business: _business,
                group: _group,
                onDay: _pickDay,
                onFilter: _filter,
                onOpen: _open,
              ),
            ),
          ),
        ],
      );

  /// At the desk: the keys T, ← → and W / M; the period above, the calendar and the date picked below.
  Widget _desk(
    CalendarSelection s,
    DateTime today,
    DateTime day,
    AsyncValue<List<MeCalendarItem>> read,
    VoidCallback retry, {
    required bool meetings,
  }) {
    return ShortcutScope(
      handlers: {
        AppShortcutId.today: () => _today(s, today),
        AppShortcutId.previousPeriod: () => _select(s.shifted(-1)),
        AppShortcutId.nextPeriod: () => _select(s.shifted(1)),
        AppShortcutId.viewWeek: () => _select(s.withView(CalendarView.week)),
        AppShortcutId.viewMonth: () => _select(s.withView(CalendarView.month)),
        // #4921 -- N sets a meeting on the day shown; the undo key takes the last move back
        if (meetings) AppShortcutId.newRecord: () => unawaited(_newMeeting(day)),
        AppShortcutId.undo: () => unawaited(_undoMove()),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MeCalendarDeskHeader(selection: s, onSelection: _select, onToday: () => _today(s, today), onJump: (d) => _jump(s, d)),
          const Divider(height: 1),
          Expanded(
            child: AsyncReadBody<List<MeCalendarItem>>(
              value: read,
              onRetry: retry,
              data: (items) => MeCalendarDeskBody(
                selection: s,
                today: today,
                day: day,
                items: items,
                business: _business,
                group: _group,
                picked: _picked,
                onDay: _pickDay,
                onFilter: _filter,
                onPick: (i) => setState(() => _picked = i?.key),
                onOpen: _open,
                onDraw: meetings ? (d) => unawaited(_newMeeting(d)) : null,
                onMove: meetings ? (i, d) => unawaited(_move(i, d)) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A new meeting on [day]: the meeting form, then the calendar read again.
  Future<void> _newMeeting(DateTime day) async {
    final set = await showMeMeetingForm(context, ref.read(meMeetingCommandsProvider), now: ref.read(clockProvider).now, day: day);
    if (set) ref.invalidate(meCalendarProvider);
  }

  /// #4921 -- the last meeting moved, to take back: its id and by how many days.
  (String, int)? _lastMove;

  /// Moves the meeting [item] to [to], its times kept, and offers Undo.
  Future<void> _move(MeCalendarItem item, DateTime to) =>
      _moveBy(item.id, to.difference(personalDateOf(item.at)).inDays, to: to);

  Future<void> _moveBy(String id, int days, {DateTime? to}) async {
    final undoing = to == null;
    if (days == 0) return;
    final result = await ref.read(meMeetingCommandsProvider).moveByDays(id, days, now: ref.read(clockProvider).now());
    if (!mounted) return;
    ref.invalidate(meCalendarProvider);
    final l10n = context.l10n;
    if (result == null) return AppSnack.info(context, l10n.meMeetingMoveNotYours, replace: true);
    if (result.outcome != MeMeetingSaved.saved) {
      return AppSnack.error(
        context,
        result.outcome == MeMeetingSaved.past ? l10n.meMeetingStartsFromNow : l10n.meMeetingSaveFailed,
        replace: true,
      );
    }
    _lastMove = undoing ? null : (id, days);
    if (to == null) return;
    AppSnack.info(
      context,
      l10n.meMeetingMoved(personalFormatOf(context).dates(DateShape.weekdayMonthDay).format(to)),
      replace: true,
      action: SnackBarAction(
        key: const ValueKey('me-calendar-move-undo'),
        label: l10n.meCalendarUndo,
        onPressed: () => unawaited(_undoMove()),
      ),
    );
  }

  /// Takes the last move back.
  Future<void> _undoMove() async {
    final last = _lastMove;
    if (last == null) return;
    _lastMove = null;
    await _moveBy(last.$1, -last.$2);
  }

  /// The dates on screen as a calendar file, every one in full: the file stays with the person.
  Future<void> _save(List<MeCalendarItem> items, DateTime today) async {
    final l10n = context.l10n;
    final text = meCalendarFileText(
      items,
      now: ref.read(clockProvider).now(),
      titleOf: (i) => meCalendarTitleOf(l10n, i),
      dayOf: personalDateOf,
    );
    final delivery = await deliverFile(
      context,
      ref,
      bytes: utf8.encode(text),
      fileName: 'calendar-${isoDay(today)}.ics',
    );
    if (mounted) announceFileDelivery(context, delivery);
  }

  void _open(MeCalendarItem item) {
    if (item.kind == MeCalendarKind.meeting) {
      unawaited(showMeMeetingSheet(context, item.id));
    } else if (item.member) {
      unawaited(widget.openBusiness(context, ref, item.businessId));
    } else {
      // the documents a business sent the person, as they received them
      unawaited(context.push(Uri(path: '/account-activity', queryParameters: {'workspace': item.businessId}).toString()));
    }
  }
}

/// The previous and the next period.
class _PeriodArrows extends StatelessWidget {
  const _PeriodArrows({required this.onStep});

  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          key: const ValueKey('me-calendar-previous'),
          tooltip: words.previousPageTooltip,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onStep(-1),
        ),
        IconButton(
          key: const ValueKey('me-calendar-next'),
          tooltip: words.nextPageTooltip,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => onStep(1),
        ),
      ],
    );
  }
}

/// The filters, the period's days and the dates of the day picked (or of the whole period on the agenda).
class _MeCalendarBody extends StatelessWidget {
  const _MeCalendarBody({
    required this.selection,
    required this.today,
    required this.day,
    required this.items,
    required this.business,
    required this.group,
    required this.onDay,
    required this.onFilter,
    required this.onOpen,
  });

  final CalendarSelection selection;
  final DateTime today;
  final DateTime day;
  final List<MeCalendarItem> items;
  final String? business;
  final CalendarGroup? group;
  final ValueChanged<DateTime> onDay;
  /// The business and the group the dates are narrowed to (null: all).
  final void Function(String? business, CalendarGroup? group) onFilter;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final businesses = meCalendarBusinesses(items);
    final shown = meCalendarShown(items, business, group);
    final groupsByDay = <DateTime, Set<CalendarGroup>>{};
    final countsByDay = <DateTime, int>{};
    for (final i in shown) {
      final d = personalDateOf(i.at);
      (groupsByDay[d] ??= {}).add(meCalendarGroupOf(i.kind));
      countsByDay[d] = (countsByDay[d] ?? 0) + 1;
    }
    final listed = selection.view == CalendarView.agenda ? shown : [for (final i in shown) if (personalDateOf(i.at) == day) i];
    return ListView(
      key: const ValueKey('me-calendar'),
      padding: AppSpacing.smH,
      children: [
        // #4921 -- each business a chip in its own hue, the same hue its dates wear below.
        _BusinessChips(businesses: businesses, business: business, onBusiness: (b) => onFilter(b, group)),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final g in CalendarGroup.values)
              FilterChip(
                key: ValueKey('me-calendar-group-${g.name}'),
                label: Text(calendarGroupLabel(l10n, g)),
                selected: group == g,
                onSelected: (on) => onFilter(business, on ? g : null),
              ),
          ],
        ),
        if (selection.view == CalendarView.week)
          LayoutBuilder(
            builder: (context, box) {
              final strip = CalendarWeekStrip(
                weekStart: selection.weekStart,
                selectedDay: day,
                today: today,
                groupsByDay: groupsByDay,
                countsByDay: countsByDay,
                onSelect: onDay,
              );
              // seven days a finger wide each, with their margins; narrower, the week scrolls sideways
              const fit = DateTime.daysPerWeek * (kMinInteractiveDimension + AppSpacing.xs) + 2 * AppSpacing.sm;
              if (box.maxWidth >= fit) return strip; // content-fit: seven finger-wide days
              // the week fades at the edge it continues past
              return EdgeFadeScroll(
                key: const ValueKey('me-calendar-week-scroll'),
                child: SizedBox(width: fit, child: strip),
              );
            },
          ),
        if (selection.view == CalendarView.month)
          CalendarMonthGrid(
            month: selection.monthStart,
            selectedDay: day,
            today: today,
            groupsByDay: groupsByDay,
            onSelect: onDay,
          ),
        if (listed.isEmpty)
          Padding(
            padding: AppSpacing.mdAll,
            child: Text(l10n.meCalendarEmpty, key: const ValueKey('me-calendar-empty')),
          ),
        for (final i in listed) _MeCalendarRow(item: i, color: meCalendarBusinessColor(context, i.businessId), onOpen: onOpen),
      ],
    );
  }
}

/// One date: its kind in its business's colour, what it is, when and where, and for a document received its number
/// and amount.
class _MeCalendarRow extends StatelessWidget {
  const _MeCalendarRow({required this.item, required this.color, required this.onOpen});

  final MeCalendarItem item;
  final Color color;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final kind = meCalendarKindLabel(l10n, item.kind);
    final amount = item.amountMinor;
    final number = item.number;
    final money = amount == null ? null : format.moneyNamed(item.currency ?? '').formatMinor(amount);
    final t = MeTokens.of(context);
    // #4921 -- a Me card: the business's hue as a stripe at its start, the date's kind in that hue.
    final tile = ListTile(
      key: ValueKey('me-calendar-item-${item.key}'),
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.cardAll),
      leading: CircleAvatar(
        radius: MeLayout.avatarRadiusLarge,
        backgroundColor: color.withValues(alpha: meCalendarTint),
        foregroundColor: color,
        child: Icon(calendarGroupIcon(meCalendarGroupOf(item.kind))),
      ),
      title: Text(item.title.isEmpty ? kind : item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      // the amount on a line of its own: beside the title it would take the tile's width on a narrow phone
      subtitle: Text(
        [
          [format.time(item.at), if (item.business.isNotEmpty) item.business, if (item.title.isNotEmpty && kind.isNotEmpty) kind].join(' · '),
          if (money != null && number != null) l10n.meCalendarInvoiceLine(number, money),
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => onOpen(item),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: MeSpace.s2),
      child: Material(
        color: t.surface,
        borderRadius: MeRadius.cardAll,
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(start: BorderSide(color: color, width: MeSpace.s1)),
          ),
          child: tile,
        ),
      ),
    );
  }
}

/// The businesses as chips in their hues, "All" first; scrolled sideways when they do not fit.
class _BusinessChips extends StatelessWidget {
  const _BusinessChips({required this.businesses, required this.business, required this.onBusiness});

  final Map<String, String> businesses;
  final String? business;
  final ValueChanged<String?> onBusiness;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.meCalendarBusinessFilter,
      container: true,
      child: EdgeFadeScroll(
        key: const ValueKey('me-calendar-business'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
          child: Row(
            children: [
              MeSourceChip(
                chipKey: const ValueKey('me-calendar-business-all'),
                label: l10n.meCalendarAllBusinesses,
                icon: Icons.layers_outlined,
                selected: business == null,
                onSelected: () => onBusiness(null),
              ),
              for (final e in businesses.entries) ...[
                const SizedBox(width: MeSpace.s2),
                MeSourceChip(
                  chipKey: ValueKey('me-calendar-business-${e.key}'),
                  label: e.value,
                  hue: meCalendarBusinessColor(context, e.key),
                  selected: business == e.key,
                  onSelected: () => onBusiness(e.key),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
