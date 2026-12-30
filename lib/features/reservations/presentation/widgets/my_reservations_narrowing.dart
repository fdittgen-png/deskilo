// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › My data › Reservations: the two lines the bookings are narrowed by.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/me_kit/me_menu.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/me_kit/me_source_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/my_reservations.dart';
import '../../domain/my_reservations_composition.dart';
import '../../providers/reservation_providers.dart';

/// How far either way the period picker lets a person browse, in years:
/// a navigation bound of the dialog, not a limit on what the host answers.
const int _pickerYears = 10;

/// What the bookings are narrowed by, in the two lines every page of Me has under its name: the views they are one of, with
/// the period at the end of the line; then the tabs and, where there are several, the businesses.
class MyReservationsNarrowing extends ConsumerWidget {
  const MyReservationsNarrowing({
    super.key,
    required this.views,
    required this.filter,
    required this.period,
    required this.businesses,
    required this.tests,
  });

  /// The choice among the views they are one of; null where they stand alone.
  final Widget? views;
  final MyReservationsFilter filter;

  /// The days shown; null until they are known.
  final MyReservationsWindow? period;
  final Map<MyReservationsBusiness, String> businesses;

  /// Those that hold test data.
  final Set<MyReservationsBusiness> tests;

  static const _keys = 'my-reservations-business';

  static String _idOf(MyReservationsBusiness business) => '${business.source}:${business.id}';

  /// The Past tab has a period of its own.
  Future<void> _pick(BuildContext context, WidgetRef ref, MyReservationsWindow period) async {
    final picked = await showAppDateRangePicker(
      context: context,
      firstDate: DateTime(period.from.year - _pickerYears),
      lastDate: DateTime(period.from.year + _pickerYears, 12, 31),
      initialDateRange: DateTimeRange(start: period.from, end: period.lastDay),
      helpText: context.l10n.myReservationsPeriodLimit(period.maxDays),
    );
    if (picked == null || !context.mounted) return;
    if (filter.tab == MyReservationsTab.past) {
      ref
          .read(myPastReservationsWindowControllerProvider.notifier)
          .cover(picked.start, picked.end);
    } else {
      ref
          .read(myReservationsWindowControllerProvider.notifier)
          .cover(picked.start, picked.end);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = this.views, period = this.period;
    final when = period == null
        ? const <Widget>[]
        : [_period(context, ref, period, signed: true), _period(context, ref, period, signed: false)];
    final line = _line(context, ref);
    return views == null && when.isEmpty
        ? line
        : MeNarrowing(choice: views ?? when.first, end: views == null ? const [] : when, apart: true, line: line);
  }

  Widget _period(BuildContext context, WidgetRef ref, MyReservationsWindow period, {required bool signed}) {
    // the year it is where the person reads the time: at New Year's Eve that of the device may be another
    final format = ref.watch(appFormatProvider), year = format.wall(ref.watch(realClockProvider).now()).year;
    final days = format.dates(
      period.from.year == year && period.lastDay.year == year ? DateShape.monthDay : DateShape.date,
    );
    return MeHolds(
      {days.format(period.from), days.format(period.lastDay)}.join(' – '),
      key: const ValueKey('my-reservations-window'),
      icon: signed ? Icons.date_range_outlined : null,
      tooltip: context.l10n.myReservationsChangePeriod,
      onPressed: () => unawaited(_pick(context, ref, period)),
    );
  }

  Widget _line(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, chosen = filter.business;
    final controller = ref.read(myReservationsFilterControllerProvider.notifier);
    final byId = {for (final business in businesses.keys) _idOf(business): business};
    final chips = [
      for (final tab in MyReservationsTab.values)
        MeSourceChip(
          chipKey: ValueKey('my-reservations-tab-${tab.name}'),
          label: _tabWords(l10n, tab),
          selected: filter.tab == tab,
          onSelected: () => controller.showTab(tab),
        ),
      if (businesses.length > 1 || chosen != null) ...[
        const MeChipDivider(),
        ...MeBusinessLine.chipsOf(
          context,
          keys: _keys,
          businesses: {for (final MapEntry(key: business, value: name) in businesses.entries) _idOf(business): name},
          tests: {for (final business in tests) _idOf(business)},
          chosen: chosen == null ? null : _idOf(chosen),
          onChosen: (id) => controller.showBusiness(byId[id]),
        ),
      ],
    ];
    return MeChipLine(
      label: l10n.recordsFilter,
      chosen: MeBusinessLine.chosenOf(chips, keys: _keys),
      chips: chips,
    );
  }
}

/// A tab's name.
String _tabWords(AppLocalizations l10n, MyReservationsTab tab) =>
    switch (tab) {
      MyReservationsTab.upcoming => l10n.myReservationsTabUpcoming,
      MyReservationsTab.past => l10n.myReservationsTabPast,
      MyReservationsTab.cancelled => l10n.myReservationsTabCancelled,
    };
