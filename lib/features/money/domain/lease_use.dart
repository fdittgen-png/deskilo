// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the places of a lease are used in one week, and what still stands on them when they are no longer the business's. The
// server names no person: a booking is a place and a time, a class its name, room, place and time.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/places/plan_places.dart';
import '../../../core/validation/pending_validation.dart';

/// One class or one booking on a place, with its instants.
@immutable
class LeaseStanding {
  const LeaseStanding({required this.place, required this.startsAt, required this.endsAt, this.title = '', this.room = ''});

  /// Reads a class or a booking; a booking has neither title nor room.
  factory LeaseStanding.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease standing');
    return LeaseStanding(
      title: r.stringOr('title'),
      room: r.stringOr('room'),
      place: r.stringOr('place'),
      startsAt: DateTime.parse(r.string('starts_at')).toUtc(),
      endsAt: DateTime.parse(r.string('ends_at')).toUtc(),
    );
  }

  final String title;
  final String room;

  /// The name of the place it stands on, which may lie in the place of the lease or around it.
  final String place;
  final DateTime startsAt;
  final DateTime endsAt;
}

/// A class of the timetable that goes on after the last day of its place.
@immutable
class LeaseWeekly {
  const LeaseWeekly({required this.title, required this.room, required this.place, required this.start, required this.from});

  /// Reads a weekly class; its hour comes as the clock of the business shows it.
  factory LeaseWeekly.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease weekly class');
    final from = DateTime.parse(r.string('from'));
    final hour = [for (final part in r.string('time').split(':')) int.parse(part)];
    return LeaseWeekly(
      title: r.stringOr('title'),
      room: r.stringOr('room'),
      place: r.stringOr('place'),
      from: from,
      start: DateTime(from.year, from.month, from.day, hour.first, hour.elementAtOrNull(1) ?? 0),
    );
  }

  final String title;
  final String room;
  final String place;

  /// The first day it loses its place, which is of its weekday.
  final DateTime from;

  /// Its hour on that day, by the clock of the business.
  final DateTime start;
}

/// What stands on the places of a lease after their last day: the first of each by time, and how many there are.
@immutable
class LeaseAfter {
  const LeaseAfter({
    this.classes = const [],
    this.bookings = const [],
    this.weekly = const [],
    int? classesTotal,
    int? bookingsTotal,
    int? weeklyTotal,
  }) : _classes = classesTotal,
       _bookings = bookingsTotal,
       _weekly = weeklyTotal;

  /// Reads the server's list.
  factory LeaseAfter.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease after');
    return LeaseAfter(
      classes: [for (final x in r.listOrAbsent('classes')) LeaseStanding.fromJson(x)],
      bookings: [for (final x in r.listOrAbsent('bookings')) LeaseStanding.fromJson(x)],
      weekly: [for (final x in r.listOrAbsent('weekly')) LeaseWeekly.fromJson(x)],
      classesTotal: r.intOrNull('classes_total'),
      bookingsTotal: r.intOrNull('bookings_total'),
      weeklyTotal: r.intOrNull('weekly_total'),
    );
  }

  /// The list [answer] carries under "after"; null when it carries none, as an older server's does not.
  static LeaseAfter? inAnswer(Object? answer) =>
      answer is Map && answer['after'] is Map ? LeaseAfter.fromJson(answer['after']) : null;

  final List<LeaseStanding> classes;
  final List<LeaseStanding> bookings;
  final List<LeaseWeekly> weekly;
  final int? _classes;
  final int? _bookings;
  final int? _weekly;

  int get classesTotal => _classes ?? classes.length;
  int get bookingsTotal => _bookings ?? bookings.length;
  int get weeklyTotal => _weekly ?? weekly.length;

  /// Whether nothing is affected.
  bool get isEmpty => classesTotal + bookingsTotal + weeklyTotal == 0;
}

/// A change of a lease that waits for a decision, with what would end with it where the server says so.
class LeaseChangeHeld extends PendingValidationException {
  const LeaseChangeHeld(super.eventId, {this.after});

  final LeaseAfter? after;
}

/// What a change of a lease came to: whether it waits for a decision, and what ends with it; null where nothing was said of it.
typedef LeaseEnding = ({LeaseAfter? after, bool held});

/// One place of a lease in one week.
@immutable
class LeasePlaceUse {
  const LeasePlaceUse({
    required this.kind,
    required this.id,
    required this.path,
    this.from,
    this.to,
    this.bookable = false,
    this.rooms = const [],
    this.classes = const [],
    this.bookings = const [],
    int? classesTotal,
    int? bookingsTotal,
  }) : _classes = classesTotal,
       _bookings = bookingsTotal;

  /// Reads one place of the week.
  factory LeasePlaceUse.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease place use');
    return LeasePlaceUse(
      kind: r.string('kind'),
      id: r.string('id'),
      path: [for (final part in r.listOrAbsent('path')) '$part'],
      from: DateTime.tryParse(r.stringOr('from')),
      to: DateTime.tryParse(r.stringOr('to')),
      bookable: r.isTrue('bookable'),
      rooms: [for (final name in r.listOrAbsent('rooms')) '$name'],
      classes: [for (final x in r.listOrAbsent('classes')) LeaseStanding.fromJson(x)],
      bookings: [for (final x in r.listOrAbsent('bookings')) LeaseStanding.fromJson(x)],
      classesTotal: r.intOrNull('classes_total'),
      bookingsTotal: r.intOrNull('bookings_total'),
    );
  }

  final String kind;
  final String id;

  /// The names from the site down to the place; empty for a place that left the plan.
  final List<String> path;

  /// The days it is covered: from the first to the last, which is open while the lease has no other end for it.
  final DateTime? from;
  final DateTime? to;

  /// Whether the place, or something in it, can be booked.
  final bool bookable;

  /// The class rooms on it, by name.
  final List<String> rooms;
  final List<LeaseStanding> classes;
  final List<LeaseStanding> bookings;
  final int? _classes;
  final int? _bookings;

  int get classesTotal => _classes ?? classes.length;
  int get bookingsTotal => _bookings ?? bookings.length;

  /// Whether nothing stood on it in the week.
  bool get unused => classesTotal + bookingsTotal == 0;

  /// The place as the plan knows it.
  PlaceRef get ref => (kind: kind, id: id);
}

/// One week of a lease, Monday to Sunday, and what ends with it.
@immutable
class LeaseUse {
  const LeaseUse({required this.from, required this.to, required this.places, this.after = const LeaseAfter()});

  /// Reads the server's answer.
  factory LeaseUse.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease use');
    return LeaseUse(
      from: DateTime.parse(r.string('from')),
      to: DateTime.parse(r.string('to')),
      places: [for (final x in r.list('places')) LeasePlaceUse.fromJson(x)],
      after: LeaseAfter.inAnswer(r.json) ?? const LeaseAfter(),
    );
  }

  final DateTime from;
  final DateTime to;
  final List<LeasePlaceUse> places;
  final LeaseAfter after;
}
