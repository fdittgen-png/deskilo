// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: every date of every business they are connected to, on the calendar the
// businesses use (the shared view bar, week strip and month grid). Each date names its business, in that business's
// colour; the person narrows by business and by group. A date of a business where they are a member opens that business;
// a document a business sent them opens as they received it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/personal_day.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../core/ui/calendar/calendar_month_grid.dart';
import '../../../core/ui/calendar/calendar_view.dart';
import '../../../core/ui/calendar/calendar_view_bar.dart';
import '../../../core/ui/calendar/calendar_week_strip.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/me_calendar.dart';
import '../providers/me_calendar_providers.dart';

/// How strongly a date's circle is tinted by its business's colour.
const _tint = 0.15;

/// Opens the business [businessId] the person is a member of.
typedef OpenMeBusiness = Future<void> Function(BuildContext context, WidgetRef ref, String businessId);

/// The group a kind of date belongs to: the same three as a business's calendar.
CalendarGroup _groupOf(MeCalendarKind kind) => switch (kind) {
  MeCalendarKind.booking || MeCalendarKind.attendedClass || MeCalendarKind.teaching => CalendarGroup.bookings,
  MeCalendarKind.invoice || MeCalendarKind.invoiceDue || MeCalendarKind.reminder => CalendarGroup.money,
  MeCalendarKind.request || MeCalendarKind.decision || MeCalendarKind.unknown => CalendarGroup.activity,
};

String _kindLabel(AppLocalizations l10n, MeCalendarKind kind) => switch (kind) {
  MeCalendarKind.booking => l10n.wordingSurfaceBooking,
  MeCalendarKind.attendedClass => l10n.meCalendarKindClass,
  MeCalendarKind.teaching => l10n.meCalendarKindTeaching,
  MeCalendarKind.request => l10n.meCalendarKindRequest,
  MeCalendarKind.decision => l10n.meCalendarKindDecision,
  MeCalendarKind.invoice => l10n.meCalendarKindInvoice,
  MeCalendarKind.invoiceDue => l10n.meCalendarKindInvoiceDue,
  MeCalendarKind.reminder => l10n.meCalendarKindReminder,
  MeCalendarKind.unknown => '',
};

/// A business's colour on the calendar: one of the scheme's accents, the same for a business wherever it is drawn.
Color _businessColor(ColorScheme scheme, List<String> businesses, String businessId) {
  final palette = [scheme.primary, scheme.tertiary, scheme.secondary, scheme.error, scheme.inversePrimary];
  final i = businesses.indexOf(businessId);
  return palette[(i < 0 ? 0 : i) % palette.length];
}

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

  CalendarSelection _current(DateTime today) =>
      _selection ??= CalendarSelection(view: CalendarView.week, anchor: today, firstWeekday: weekStartOf(personalFormatOf(context)));

  MeCalendarPeriod _period(CalendarSelection s) => switch (s.view) {
    CalendarView.month => (from: s.monthStart, to: s.monthEnd),
    _ => (from: s.from, to: s.to),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = personalDateOf(ref.watch(clockProvider).now());
    final s = _current(today);
    final day = _day ?? today;
    final read = ref.watch(meCalendarProvider(_period(s)));
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context), title: Text(l10n.meCalendarTitle)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CalendarViewBar(
            view: s.view,
            onView: (v) => setState(() => _selection = s.withView(v)),
            onToday: () => setState(() {
              _selection = CalendarSelection(view: s.view, anchor: today, firstWeekday: s.firstWeekday);
              _day = today;
            }),
          ),
          _PeriodArrows(onStep: (n) => setState(() => _selection = s.shifted(n))),
          Expanded(
            child: AsyncReadBody<List<MeCalendarItem>>(
              value: read,
              onRetry: () => ref.invalidate(meCalendarProvider(_period(s))),
              data: (items) => _MeCalendarBody(
                selection: s,
                today: today,
                day: day,
                items: items,
                business: _business,
                group: _group,
                onDay: (d) => setState(() => _day = d),
                onFilter: (business, group) => setState(() {
                  _business = business;
                  _group = group;
                }),
                onOpen: _open,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _open(MeCalendarItem item) {
    if (item.member) {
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
    final businesses = <String, String>{for (final i in items) i.businessId: i.business};
    final order = businesses.keys.toList();
    final shown = [
      for (final i in items)
        if ((business == null || i.businessId == business) && (group == null || _groupOf(i.kind) == group)) i,
    ];
    final groupsByDay = <DateTime, Set<CalendarGroup>>{};
    final countsByDay = <DateTime, int>{};
    for (final i in shown) {
      final d = personalDateOf(i.at);
      (groupsByDay[d] ??= {}).add(_groupOf(i.kind));
      countsByDay[d] = (countsByDay[d] ?? 0) + 1;
    }
    final listed = selection.view == CalendarView.agenda ? shown : [for (final i in shown) if (personalDateOf(i.at) == day) i];
    return ListView(
      key: const ValueKey('me-calendar'),
      padding: AppSpacing.smH,
      children: [
        AppDropdownField<String?>(
          key: const ValueKey('me-calendar-business'),
          label: l10n.meCalendarBusinessFilter,
          value: business,
          items: [(null, l10n.meCalendarAllBusinesses), for (final e in businesses.entries) (e.key, e.value)],
          onChanged: (b) => onFilter(b, group),
        ),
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
          CalendarWeekStrip(
            weekStart: selection.weekStart,
            selectedDay: day,
            today: today,
            groupsByDay: groupsByDay,
            countsByDay: countsByDay,
            onSelect: onDay,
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
        for (final i in listed) _MeCalendarRow(item: i, color: _businessColor(Theme.of(context).colorScheme, order, i.businessId), onOpen: onOpen),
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
    final kind = _kindLabel(l10n, item.kind);
    final amount = item.amountMinor;
    final number = item.number;
    final money = amount == null ? null : format.moneyNamed(item.currency ?? '').formatMinor(amount);
    return ListTile(
      key: ValueKey('me-calendar-item-${item.key}'),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: _tint),
        foregroundColor: color,
        child: Icon(calendarGroupIcon(_groupOf(item.kind)), size: 20),
      ),
      title: Text(item.title.isEmpty ? kind : item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [format.time(item.at), item.business, if (item.title.isNotEmpty && kind.isNotEmpty) kind].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (money != null && number != null) Text(l10n.meCalendarInvoiceLine(number, money)),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: () => onOpen(item),
    );
  }
}
