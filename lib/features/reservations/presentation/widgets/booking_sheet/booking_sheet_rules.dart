// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the booking sheet's rules, apart from its state: whose booking it starts as, when the subject is shown,
// when the edited window is live, the longest grid duration, and how a picked time moves the window. Pure: no
// widget, and no workspace clock -- the sheet passes the instants it built on it.
import '../../../../../core/time/calendar_days.dart';

/// #638 — the subject defaults to me, EXCEPT when the caller offered a roster I am not part of (a delegated admin
/// who may assign a whole level without holding the personal grant): the booking then lands on the first
/// candidate, never silently on a subject the server refuses.
String? initialBookingSubject(List<({String id, String name})> members, String? myId) =>
    members.isEmpty || members.any((m) => m.id == myId) ? myId : members.first.id;

/// Shown whenever there is a real choice OR the only subject is not me — the actor must always SEE who it lands
/// on (#638, the rule the deleted level sheet enforced).
bool offersBookingSubjectChoice(List<({String id, String name})> members, String? myId) =>
    members.length > 1 || (members.length == 1 && members.first.id != myId);

/// #772/#2016 — the edited window contains this very moment. A walk-up never is (it IS the check-in); without a
/// known [now], what the caller saw when it opened the sheet ([opened]) stands.
bool bookingWindowIsLive(({DateTime start, DateTime end}) window,
    {required bool walkUp, required DateTime? now, required bool opened}) {
  if (walkUp) return false;
  if (now == null) return opened;
  return !window.start.isAfter(now) && window.end.isAfter(now);
}

/// The longest grid-aligned duration from [start] (#574): bounded by the next reservation on the seat ([cap]) or
/// the day's [lastSlot], floored to the [step].
int longestGridMinutes(DateTime start, {required DateTime? cap, required DateTime lastSlot, required int step}) {
  final limit = cap != null && cap.isBefore(lastSlot) ? cap : lastSlot;
  final minutes = limit.difference(start).inMinutes;
  return (minutes ~/ step) * step;
}

/// The slider's position as whole grid steps.
int gridMinutesOf(double value, int step) => (value / step).round() * step;

/// A picked "until": not after the start, it is the next day's; it never passes the [cap].
DateTime endAfterUntilPick(DateTime picked, {required DateTime start, required DateTime? cap}) {
  var end = picked;
  if (!end.isAfter(start)) end = addCalendarDays(end, 1);
  if (cap != null && end.isAfter(cap)) end = cap;
  return end;
}

/// A picked "from": the [window] keeps its length and moves with it, up to the next booking ([cap]) or the [lastSlot] of
/// the day, never shorter than one [slot]. A cap before the new start belongs to another gap and limits nothing here.
({DateTime start, DateTime end}) windowAfterFromPick(
  DateTime start, {
  required ({DateTime start, DateTime end}) window,
  required DateTime? cap,
  required DateTime lastSlot,
  required Duration slot,
}) {
  var end = start.add(window.end.difference(window.start));
  if (end.isAfter(lastSlot)) end = lastSlot;
  if (cap != null && cap.isAfter(start) && end.isAfter(cap)) end = cap;
  final shortest = start.add(slot);
  return (start: start, end: end.isBefore(shortest) ? shortest : end);
}
