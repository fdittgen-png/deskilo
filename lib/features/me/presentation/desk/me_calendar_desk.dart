// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's calendar at the desk, laid out as a business's desk calendar: the period, the view and Today
// above; the businesses and the groups down the left; the week, the month or the agenda across the monitor; and beside
// it the day picked, or the date picked with what it is and where it opens. The keys T, ← → and W / M come from the
// registry.
import 'package:flutter/material.dart';

import '../../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/personal_day.dart';
import '../../../../core/ui/calendar/calendar_group_style.dart';
import '../../../../core/ui/calendar/calendar_month_grid.dart';
import '../../../../core/ui/calendar/calendar_view.dart';
import '../../domain/me_calendar.dart';
import '../kit/me_source_chip.dart';
import '../kit/me_tokens.dart';
import '../me_calendar_style.dart';
import 'me_calendar_desk_grid.dart';

/// The filters' column: the businesses' names and the three groups.
const double _filtersWidth = 260;

/// The pane beside the calendar: a day's dates or one date.
const double _paneWidth = 340;

/// The period, the view and Today: the controls above the calendar.
class MeCalendarDeskHeader extends StatelessWidget {
  const MeCalendarDeskHeader({
    super.key,
    required this.selection,
    required this.onSelection,
    required this.onToday,
  });

  final CalendarSelection selection;
  final ValueChanged<CalendarSelection> onSelection;
  final VoidCallback onToday;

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
    required this.onJump,
  });

  /// #4921 -- a day picked on the mini month: the calendar moves to it.
  final ValueChanged<DateTime> onJump;

  final CalendarSelection selection;
  final DateTime today;
  final DateTime day;
  final List<MeCalendarItem> items;
  final String? business;
  final CalendarGroup? group;

  /// The key of the date picked, shown in the pane (null: the day's dates).
  final String? picked;
  final ValueChanged<DateTime> onDay;
  final void Function(String? business, CalendarGroup? group) onFilter;
  final ValueChanged<MeCalendarItem?> onPick;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final businesses = meCalendarBusinesses(items);
    Color colorOf(String id) => meCalendarBusinessColor(context, id);
    final byDay = <DateTime, List<MeCalendarItem>>{};
    for (final i in meCalendarShown(items, business, group)) {
      (byDay[personalDateOf(i.at)] ??= []).add(i);
    }
    Widget chip(MeCalendarItem i, {bool compact = false}) => MeCalendarChip(
      item: i,
      color: colorOf(i.businessId),
      picked: i.key == picked,
      compact: compact,
      // recorder-key-exempt: the chip keys its own InkWell (me-calendar-desk-item-…)
      onTap: () => onPick(i),
    );
    final pickedItem = [
      for (final i in items)
        if (i.key == picked) i,
    ].firstOrNull;
    return Row(
      key: const ValueKey('me-calendar-desk'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: _filtersWidth,
          child: _Filters(
            today: today,
            day: day,
            groupsByDay: {for (final e in byDay.entries) e.key: {for (final i in e.value) meCalendarGroupOf(i.kind)}},
            onJump: onJump,
            businesses: businesses,
            colorOf: colorOf,
            business: business,
            group: group,
            onFilter: onFilter,
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: switch (selection.view) {
            CalendarView.week => MeCalendarWeekColumns(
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
          },
        ),
        const VerticalDivider(width: 1),
        SizedBox(
          width: _paneWidth,
          child: pickedItem == null
              ? _DayPane(day: day, dates: byDay[day] ?? const [], chip: chip)
              : _DatePane(
                  item: pickedItem,
                  color: colorOf(pickedItem.businessId),
                  onBack: () => onPick(null),
                  onOpen: onOpen,
                ),
        ),
      ],
    );
  }
}

/// The businesses, each in its colour, and the groups: what the calendar is narrowed to.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.today,
    required this.day,
    required this.groupsByDay,
    required this.onJump,
    required this.businesses,
    required this.colorOf,
    required this.business,
    required this.group,
    required this.onFilter,
  });

  final DateTime today;
  final DateTime day;
  final Map<DateTime, Set<CalendarGroup>> groupsByDay;
  final ValueChanged<DateTime> onJump;
  final Map<String, String> businesses;
  final Color Function(String id) colorOf;
  final String? business;
  final CalendarGroup? group;
  final void Function(String? business, CalendarGroup? group) onFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const ValueKey('me-calendar-filters'),
      padding: AppSpacing.smAll,
      children: [
        // #4921 -- the mini month: a day anywhere in it moves the calendar there.
        CalendarMonthGrid(
          key: const ValueKey('me-calendar-mini-month'),
          month: DateTime(day.year, day.month),
          selectedDay: day,
          today: today,
          groupsByDay: groupsByDay,
          onSelect: onJump,
        ),
        const Divider(),
        Padding(
          padding: AppSpacing.smAll,
          child: Text(l10n.meCalendarBusinessFilter, style: text.titleSmall),
        ),
        // #4921 -- each business a chip in its own hue, the hue its dates wear on the grid.
        Wrap(
          spacing: MeSpace.s2,
          runSpacing: MeSpace.s2,
          children: [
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
          ],
        ),
        const Divider(),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final g in CalendarGroup.values)
              FilterChip(
                key: ValueKey('me-calendar-group-${g.name}'),
                showCheckmark: false,
                avatar: Icon(
                  calendarGroupIcon(g),
                  size: 16,
                  color: calendarGroupColor(Theme.of(context).colorScheme, g),
                ),
                label: Text(calendarGroupLabel(l10n, g)),
                selected: group == g,
                onSelected: (on) => onFilter(business, on ? g : null),
              ),
          ],
        ),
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
    final kind = meCalendarKindLabel(l10n, item.kind);
    final amount = item.amountMinor;
    final number = item.number;
    final until = item.until;
    final when = [
      format.dates(DateShape.weekdayDate).format(item.at),
      format.time(item.at),
      if (until != null) format.time(until),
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
            child: Icon(calendarGroupIcon(meCalendarGroupOf(item.kind))),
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
            item.member
                ? l10n.meCalendarOpenBusiness(item.business)
                : l10n.meCalendarOpenReceived,
          ),
        ),
      ],
    );
  }
}
