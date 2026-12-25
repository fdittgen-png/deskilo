// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who gave a class of Studio Brighton's past. Dalia gives them all, but for one Pilates Mat of last month: she was away and
// Emil stood in for her. The class is one of the history's own, picked by a rule that holds for every day the Demo starts on.
import '../../time/calendar_days.dart';
import '../data/demo_money.dart' show demoStudioPilatesMatId;
import 'demo_studio_class_worth.dart';
import 'demo_studio_history_seed.dart';

/// The two who teach at the studio, among its practitioners.
const demoStudioDaliaId = 'demo-studio-dalia', demoStudioEmilId = 'demo-studio-emil';

/// How long a massage of Emil's takes.
const demoStudioMassageMinutes = 60;

/// The first day of the last full month before [today]: the one the statements are for.
DateTime demoStudioFeeMonth(DateTime today) => DateTime(today.year, today.month - 1);

/// The first [count] days of the month [month] that fall on one of [weekdays].
List<DateTime> demoStudioDaysOf(DateTime month, Set<int> weekdays, int count) => [
  for (var day = month; day.month == month.month; day = addCalendarDays(day, 1))
    if (weekdays.contains(day.weekday)) day,
].take(count).toList();

/// When the massages of the month [month] were to begin, on the studio's clock: six, at midday on Wednesdays and Thursdays.
List<DateTime> demoStudioMassages(DateTime month) => [
  for (final day in demoStudioDaysOf(month, const {DateTime.wednesday, DateTime.thursday}, 6))
    DateTime(day.year, day.month, day.day, 12),
];

/// When [held] began, on the studio's clock.
DateTime demoStudioStartOf(DemoStudioHeldClass held) =>
    DateTime(held.day.year, held.day.month, held.day.day, held.startMinute ~/ 60, held.startMinute % 60);

/// The practitioner who gave the class [classId] of [history].
String demoStudioTeacherOf(DemoStudioHistory history, String classId) =>
    demoStudioStandIn(history)?.id == classId ? demoStudioEmilId : demoStudioDaliaId;

/// The class Emil stood in for Dalia at: the first Pilates Mat of last month that somebody paid for, whose worth waits for
/// nothing, and that does not meet one of his massages. Null when the month has none: then he stood in for nobody.
DemoStudioHeldClass? demoStudioStandIn(DemoStudioHistory history) =>
    (_standIns[history] ??= (held: _standInOf(history))).held;

final _standIns = Expando<({DemoStudioHeldClass? held})>('demo studio stand-in');

/// Looks for the class [demoStudioStandIn] answers.
DemoStudioHeldClass? _standInOf(DemoStudioHistory history) {
  final month = demoStudioFeeMonth(history.today);
  final massages = demoStudioMassages(month);
  bool meetsMassage(DemoStudioHeldClass held) {
    final start = demoStudioStartOf(held);
    return massages.any(
      (m) =>
          start.isBefore(m.add(const Duration(minutes: demoStudioMassageMinutes))) &&
          m.isBefore(start.add(Duration(minutes: held.minutes))),
    );
  }

  bool paid(DemoStudioHeldClass held) {
    final worth = demoStudioClassWorth(history, held.id);
    return worth.minor > 0 && !worth.missing.any((gap) => gap.waits);
  }

  return history.classes
      .where(
        (c) =>
            c.serviceId == demoStudioPilatesMatId &&
            c.day.year == month.year &&
            c.day.month == month.month &&
            !meetsMassage(c) &&
            paid(c),
      )
      .firstOrNull;
}
