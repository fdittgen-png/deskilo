// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Reserve hub tells the task recorder (#1865, #1881): the steps a
// person takes on it. One place for the action ids and their payloads, so the
// screen, its header and its views carry none of them (#2494).





import '../../../../core/observe/chosen_values.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/time/workspace_time.dart';
import '../../domain/booking_tasks.dart';

/// Reports what a person does on the page where places are reserved.
class ReserveHubRecorder {
  const ReserveHubRecorder();

  /// The form was entered.
  void openedReserve() => taskObserver.step(BookingActions.openReserve);

  /// The view switched to [mode] (`plan`, `list`, `day`, `week`, `month`).
  void switchedView(String mode) => taskObserver.step(BookingActions.switchView,
      payload: {'view_mode': mode});

  /// The browsed day moved to [day].
  void selectedDate(DateTime day, DateTime today) =>
      taskObserver.step(BookingActions.selectDate,
          payload: {'date_relation': dateRelation(day, today)},
          values: dayValues(day));

  /// A canonical window (Morning, Afternoon, Full day, a chip) was picked.
  void selectedPeriod(DateTime start, DateTime end) => taskObserver.step(BookingActions.selectPeriod,
      payload: {
        'period': periodOf(
            startHour: WorkspaceTime.wall(start).hour,
            length: end.difference(start)),
      },
      values: periodValues(start, end));

  /// A hand-picked from→to window.
  void selectedCustomPeriod(DateTime from, DateTime to) => taskObserver.step(BookingActions.selectPeriod,
      payload: const {'period': 'custom'}, values: periodValues(from, to));

  void selectedLevel() => taskObserver.step(BookingActions.selectLevel);

  /// A seat was tapped in the [mode] view (`plan` or `list`).
  void selectedSeat(String mode, String seatName) =>
      taskObserver.step(BookingActions.selectResource,
          payload: {'view_mode': mode, 'resource_kind': 'desk'},
          values: resourceValues(seatName));
}
