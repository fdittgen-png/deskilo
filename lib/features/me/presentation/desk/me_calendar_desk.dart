// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's calendar at the desk, laid out as a business's desk calendar: the period, the view and Today
// above; the businesses and the groups down the left; the week, the month or the agenda across the monitor; and beside
// it the day picked, or the date picked with what it is and where it opens. The keys T, ← → and W / M come from the
// registry.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/calendar/calendar_group_style.dart';
import '../../../../core/ui/calendar/calendar_view.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/edge_fade_scroll.dart';
import '../../domain/me_calendar.dart';
import '../kit/me_source_chip.dart';
import '../kit/me_tokens.dart';
import '../me_calendar_style.dart';
import 'me_calendar_desk_grid.dart';

/// The filters' column: the businesses' names, the three groups and the projects.
const double _filtersWidth = 260;

/// How wide a meeting is drawn while it is carried.
const double _dragWidth = 200;

/// The narrowest a day of the week is drawn: a date in it stays a finger wide.
const double _dayMinWidth = MeLayout.minTarget + 2 * MeSpace.s4;

// content-fit: the filters' column, the date's pane and seven days a finger wide each
const double _sideFit = _filtersWidth + _paneWidth + DateTime.daysPerWeek * _dayMinWidth;

/// How wide the day to go to is drawn in the header.
const double _goToWidth = 220;

/// How far, either way, the month picker reaches from the period shown.
const int _goToYears = 5;

/// The pane beside the calendar: a day's dates or one date.
const double _paneWidth = 340;

/// The period, the view and Today: the controls above the calendar.
class MeCalendarDeskHeader extends StatelessWidget {
  const MeCalendarDeskHeader({
    super.key,
    required this.selection,
    required this.onSelection,
    required this.onToday,
    required this.onJump,
  });

  final CalendarSelection selection;
  final ValueChanged<CalendarSelection> onSelection;
  final VoidCallback onToday;

  /// #4921 -- a day picked on the month: the calendar moves to it, and it is the day shown.
  final ValueChanged<DateTime> onJump;

  String _label(BuildContext context, AppFormat format) {
    final s = selection;
    final monthDay = format.dates(DateShape.monthDay);
    return switch (s.view) {
      CalendarView.week =>
        '${monthDay.format(s.weekStart)} – ${monthDay.format(DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + 6))}',
      CalendarView.month => format.dates(DateShape.monthYear).format(s.anchor),
      CalendarView.agenda =>
        '${context.l10n.calendarAgendaRange(calendarAgendaDays)} · ${monthDay.format(s.anchor)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IconButton(
            key: const ValueKey('me-calendar-previous'),
            tooltip: l10n.calendarPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onSelection(selection.shifted(-1)),
          ),
          Text(
            _label(context, personalFormatOf(context)),
            key: const ValueKey('me-calendar-period'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          IconButton(
            key: const ValueKey('me-calendar-next'),
            tooltip: l10n.calendarNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onSelection(selection.shifted(1)),
          ),
          TextButton(
            key: const ValueKey('me-calendar-today'),
            onPressed: onToday,
            child: Text(l10n.calendarToday),
          ),
          // #4921 -- the day to go to, typed or picked on the month: the calendar moves there.
          SizedBox(
            width: _goToWidth,
            child: AppDateField(
              key: const ValueKey('me-calendar-go-to-date'),
              label: MaterialLocalizations.of(context).datePickerHelpText,
              value: selection.anchor,
              first: DateTime(selection.anchor.year - _goToYears),
              last: DateTime(selection.anchor.year + _goToYears),
              onChanged: (read) {
                if (read.date case final d?) onJump(d);
              },
            ),
          ),
          SegmentedButton<CalendarView>(
            key: const ValueKey('me-calendar-view'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: CalendarView.week,
                label: Text(l10n.calendarViewWeek),
              ),
              ButtonSegment(
                value: CalendarView.month,
                label: Text(l10n.reserveMonthView),
              ),
              ButtonSegment(
                value: CalendarView.agenda,
                label: Text(l10n.calendarViewAgenda),
              ),
            ],
            selected: {selection.view},
            onSelectionChanged: (v) => onSelection(selection.withView(v.first)),
          ),
        ],
      ),
    );
  }
}

/// The filters, the calendar and the pane beside it.
class MeCalendarDeskBody extends StatelessWidget {
  const MeCalendarDeskBody({
    super.key,
    required this.selection,
    required this.today,
    required this.day,
    required this.items,
    required this.business,
    required this.group,
    required this.picked,
    required this.onDay,
    required this.onFilter,
    required this.onPick,
    required this.onOpen,
    this.onDraw,
    this.onMove,
  });

  /// #4921 -- a new meeting on a day of the week; null where meetings are hidden.
  final ValueChanged<DateTime>? onDraw;

  /// #4921 -- a meeting dropped on another day of the week; null where meetings are hidden.
  final void Function(MeCalendarItem item, DateTime day)? onMove;

  final CalendarSelection selection;
  final DateTime today;
  final DateTime day;
  final List<MeCalendarItem> items;
  final String? business;
  final MeCalendarFilter? group;

  /// The key of the date picked, shown in the pane (null: the day's dates).
  final String? picked;
  final ValueChanged<DateTime> onDay;
  final void Function(String? business, MeCalendarFilter? group) onFilter;
  final ValueChanged<MeCalendarItem?> onPick;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final businesses = meCalendarBusinesses(items);
    Color colorOf(String id) => meCalendarBusinessColor(context, id);
    final byDay = <DateTime, List<MeCalendarItem>>{};
    for (final i in meCalendarShown(items, business, group)) {
      (byDay[i.shownOn] ??= []).add(i);
    }
    Widget chip(MeCalendarItem i, {bool compact = false}) {
      final drawn = MeCalendarChip(
        item: i,
        color: colorOf(i.businessId),
        picked: i.key == picked,
        compact: compact,
        // recorder-key-exempt: the chip keys its own InkWell (me-calendar-desk-item-…)
        onTap: () => onPick(i),
      );
      // #4921 -- a meeting is carried to another day; a business's date is read-only.
      if (compact || onMove == null || i.kind != MeCalendarKind.meeting) return drawn;
      return Draggable<MeCalendarItem>(
        data: i,
        feedback: SizedBox(width: _dragWidth, child: Material(type: MaterialType.transparency, child: drawn)),
        childWhenDragging: Opacity(opacity: MeMotion.draggedOpacity, child: drawn),
        child: drawn,
      );
    }
    final pickedItem = [
      for (final i in items)
        if (i.key == picked) i,
    ].firstOrNull;
    final filters = _Filters(
      businesses: businesses,
      colorOf: colorOf,
      business: business,
      group: group,
      offered: MeCalendarFilter.offered(items, group),
      onFilter: onFilter,
    );
    final grid = switch (selection.view) {
            CalendarView.week => MeCalendarWeekColumns(
              onDraw: onDraw,
              onMove: onMove,
              weekStart: selection.weekStart,
              today: today,
              day: day,
              byDay: byDay,
              chip: chip,
              onDay: onDay,
            ),
            CalendarView.month => MeCalendarMonthCells(
              month: selection.monthStart,
              today: today,
              day: day,
              byDay: byDay,
              chip: chip,
              onDay: onDay,
            ),
            CalendarView.agenda => MeCalendarAgendaDays(
              byDay: byDay,
              chip: chip,
              onDay: onDay,
            ),
          };
    final pane = SizedBox(
      width: _paneWidth,
      child: pickedItem == null
              ? _DayPane(day: day, dates: byDay[day] ?? const [], chip: chip)
              : _DatePane(
                  item: pickedItem,
                  color: colorOf(pickedItem.businessId),
                  onBack: () => onPick(null),
                  onOpen: onOpen,
                ),
    );
    // #4921 -- the week keeps a finger's width per day: where the filters' column would take it, they ride above.
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth >= _sideFit;
        final calendar = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (side) ...[SizedBox(width: _filtersWidth, child: filters), const VerticalDivider(width: 1)],
            Expanded(child: grid),
            const VerticalDivider(width: 1),
            pane,
          ],
        );
        return side
            ? KeyedSubtree(key: const ValueKey('me-calendar-desk'), child: calendar)
            : Column(
                key: const ValueKey('me-calendar-desk'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [filters.inline(), const Divider(height: 1), Expanded(child: calendar)],
              );
      },
    );
  }
}

/// The businesses, each in its colour, and the groups: what the calendar is narrowed to.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.businesses,
    this.inlined = false,
    required this.colorOf,
    required this.business,
    required this.group,
    required this.offered,
    required this.onFilter,
  });

  /// The filters shown as chips.
  final List<MeCalendarFilter> offered;

  final Map<String, String> businesses;
  final Color Function(String id) colorOf;

  /// One row above the calendar instead of a column beside it.
  final bool inlined;

  _Filters inline() =>
      _Filters(businesses: businesses, colorOf: colorOf, business: business, group: group, offered: offered, onFilter: onFilter, inlined: true);
  final String? business;
  final MeCalendarFilter? group;
  final void Function(String? business, MeCalendarFilter? group) onFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4921 -- each business a chip in its own hue, the hue its dates wear on the grid.
    final sources = [
      MeSourceChip(
        chipKey: const ValueKey('me-calendar-business-all'),
        label: l10n.meCalendarAllBusinesses,
        icon: Icons.layers_outlined,
        selected: business == null,
        onSelected: () => onFilter(null, group),
      ),
      for (final e in businesses.entries)
        MeSourceChip(
          chipKey: ValueKey('me-calendar-business-${e.key}'),
          label: e.value,
          hue: colorOf(e.key),
          selected: business == e.key,
          onSelected: () => onFilter(e.key, group),
        ),
    ];
    final groups = [
      for (final g in offered)
        FilterChip(
          key: ValueKey('me-calendar-group-${g.name}'),
          showCheckmark: false,
          avatar: Icon(g.icon, size: MeSpace.s4, color: calendarGroupColor(Theme.of(context).colorScheme, g.group)),
          label: Text(g.label(l10n)),
          selected: group == g,
          onSelected: (on) => onFilter(business, on ? g : null),
        ),
    ];
    if (inlined) {
      return Semantics(
        label: l10n.meCalendarBusinessFilter,
        container: true,
        child: EdgeFadeScroll(
          key: const ValueKey('me-calendar-filters'),
          child: Padding(
            padding: const EdgeInsets.all(MeSpace.s2),
            child: Row(
              children: [
                for (final c in [...sources, const SizedBox(height: MeLayout.minTarget, child: VerticalDivider()), ...groups]) ...[c, const SizedBox(width: MeSpace.s2)],
              ],
            ),
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey('me-calendar-filters'),
      padding: AppSpacing.smAll,
      children: [
        Padding(
          padding: AppSpacing.smAll,
          child: Text(l10n.meCalendarBusinessFilter, style: Theme.of(context).textTheme.titleSmall),
        ),
        Wrap(spacing: MeSpace.s2, runSpacing: MeSpace.s2, children: sources),
        const Divider(),
        Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs, children: groups),
      ],
    );
  }
}

/// The day picked: its dates, or that it has none.
class _DayPane extends StatelessWidget {
  const _DayPane({required this.day, required this.dates, required this.chip});

  final DateTime day;
  final List<MeCalendarItem> dates;
  final MeCalendarChipOf chip;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('me-calendar-day-pane'),
      padding: AppSpacing.lgAll,
      children: [
        Text(
          personalFormatOf(context).dates(DateShape.weekdayDate).format(day),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        if (dates.isEmpty)
          Text(
            context.l10n.meCalendarEmpty,
            key: const ValueKey('me-calendar-empty'),
          ),
        for (final i in dates) chip(i),
      ],
    );
  }
}

/// One date: what it is, its business, when, for a document received its number and amount, and where it opens.
class _DatePane extends StatelessWidget {
  const _DatePane({
    required this.item,
    required this.color,
    required this.onBack,
    required this.onOpen,
  });

  final MeCalendarItem item;
  final Color color;
  final VoidCallback onBack;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final text = Theme.of(context).textTheme;
    final kind = meCalendarItemKind(l10n, item);
    final amount = item.amountMinor;
    final number = item.number;
    final until = item.until;
    final when = [
      format.dates(DateShape.weekdayDate).format(item.day ?? item.at),
      meCalendarTimeOf(l10n, format, item),
      if (until != null && !item.allDay) format.time(until),
    ].join(' · ');
    return ListView(
      key: ValueKey('me-calendar-date-pane-${item.key}'),
      padding: AppSpacing.lgAll,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconButton(
            key: const ValueKey('me-calendar-date-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: meCalendarTint),
            foregroundColor: color,
            child: Icon(meDateIcon(item.kind)),
          ),
          title: Text(meCalendarTitleOf(l10n, item), style: text.titleMedium),
          subtitle: kind.isEmpty || item.title.isEmpty ? null : Text(kind),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.circle, color: color, size: 14),
          title: Text(item.business),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: Text(when),
        ),
        if (amount != null && number != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(
              l10n.meCalendarInvoiceLine(
                number,
                format.moneyNamed(item.currency ?? '').formatMinor(amount),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.tonal(
          key: const ValueKey('me-calendar-date-open'),
          onPressed: () => onOpen(item),
          child: Text(
            item.kind == MeCalendarKind.attendedClass || item.kind == MeCalendarKind.teaching
                ? kind
                : item.member
                ? l10n.meCalendarOpenBusiness(item.business)
                : l10n.meCalendarOpenReceived,
          ),
        ),
      ],
    );
  }
}
