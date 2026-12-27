// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What still stands on the places of a lease after their last day, to be looked through: nothing is done with it here.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/lease_use.dart';

/// Says what a change of a lease came to: a notice when nothing ends with it, and the list to look through otherwise. A server
/// that says nothing of it leaves the usual notice.
Future<void> sayLeaseEnding(BuildContext context, LeaseEnding ending) async {
  final l10n = context.l10n;
  switch (ending) {
    // that it waits for a decision was said when it was sent
    case (after: null, held: true):
      return;
    case (after: null, held: false):
      AppSnack.success(context, l10n.leaseSaved);
    case (after: LeaseAfter(isEmpty: true), held: true):
      AppSnack.info(context, l10n.leaseAfterNothingHeld, replace: true);
    case (after: LeaseAfter(isEmpty: true), held: false):
      AppSnack.success(context, l10n.leaseAfterNothing);
    case (after: final after?, :final held):
      await showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SheetShell(
          title: l10n.leaseAfterTitle,
          children: [LeaseAfterList(key: const ValueKey('lease-after'), after: after, held: held)],
        ),
      );
  }
}

/// The weekly classes, the classes and the bookings that end with a lease or a place of it, as plain text.
class LeaseAfterList extends StatelessWidget {
  const LeaseAfterList({required this.after, this.held = false, super.key});

  final LeaseAfter after;

  /// Whether the end is only asked for and waits for a decision.
  final bool held;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (held) Text(l10n.leaseAfterHeld, key: const ValueKey('lease-after-held')),
        Text(l10n.leaseAfterIntro),
        if (after.weeklyTotal > 0)
          LeaseUseGroup(
            title: l10n.leaseAfterWeekly(after.weeklyTotal),
            total: after.weeklyTotal,
            lines: [
              for (final w in after.weekly)
                (
                  what: leaseClassWords(context, w.title, w.room),
                  where: w.place,
                  when: l10n.leaseAfterWeeklyWhen(
                    format.dates(DateShape.weekdayLong).format(w.from),
                    format.wallTime(w.start),
                    format.dates(DateShape.date).format(w.from),
                  ),
                ),
            ],
          ),
        if (after.classesTotal > 0)
          LeaseUseGroup.standing(context, l10n.leaseUseClasses(after.classesTotal), after.classes, after.classesTotal, named: true),
        if (after.bookingsTotal > 0)
          LeaseUseGroup.standing(context, l10n.leaseUseBookings(after.bookingsTotal), after.bookings, after.bookingsTotal),
      ],
    );
  }
}

/// A class in words: its name and its room.
String leaseClassWords(BuildContext context, String title, String room) =>
    [if (title.isEmpty) context.l10n.leaseUseClassUnnamed else title, if (room.isNotEmpty) room].join(' · ');

/// One line of a group: a class with its room, or nothing for a booking; the place; the day and the hours.
typedef LeaseUseLine = ({String what, String where, String when});

/// How many there are, the first of them, and that there are more where the list does not hold all.
class LeaseUseGroup extends StatelessWidget {
  const LeaseUseGroup({required this.title, required this.lines, required this.total, super.key});

  /// The group of classes ([named]) or bookings [standing], their hours by the clock of the business.
  factory LeaseUseGroup.standing(
    BuildContext context,
    String title,
    List<LeaseStanding> standing,
    int total, {
    bool named = false,
  }) {
    final clock = businessClockFormatOf(context);
    String when(LeaseStanding s) {
      final first = clock.datesAndTime(DateShape.weekdayDate, s.startsAt);
      final sameDay = clock.date(s.startsAt) == clock.date(s.endsAt);
      return '$first – ${sameDay ? clock.time(s.endsAt) : clock.datesAndTime(DateShape.weekdayDate, s.endsAt)}';
    }

    return LeaseUseGroup(
      title: title,
      total: total,
      lines: [
        for (final s in standing)
          (what: named ? leaseClassWords(context, s.title, s.room) : '', where: s.place, when: when(s)),
      ],
    );
  }

  final String title;
  final List<LeaseUseLine> lines;
  final int total;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.labelLarge),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text([if (line.what.isNotEmpty) line.what, line.where, line.when].join('\n'), style: text.bodyMedium),
            ),
          if (total > lines.length)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(context.l10n.leaseUseFirstShown(lines.length, total), style: text.bodySmall),
            ),
        ],
      ),
    );
  }
}
