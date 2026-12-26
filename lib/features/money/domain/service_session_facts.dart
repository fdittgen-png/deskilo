// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- how a service is offered as a session (`services.offered_as`, 1065): as a class, an appointment or a
// course, with a usual capacity, a level, the kind of room it needs and its delivery. A service not offered as one carries
// [ServiceSessionFacts.none]. A value a newer server sends reads as `unknown` and is never written back on a guess.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// How a service is offered as a session.
enum ServiceOffer {
  klass('class'),
  appointment('appointment'),
  course('course'),

  /// A way a newer server offers it: shown as not known, never written.
  unknown('');

  const ServiceOffer(this.wire);
  final String wire;

  /// The offer [wire] names; null for a service not offered as a session.
  static ServiceOffer? of(String? wire) => wire == null
      ? null
      : values.firstWhere((o) => o != unknown && o.wire == wire, orElse: () => unknown);
}

/// Where a session of the service takes place.
enum ServiceDelivery {
  onSite('on_site'),
  online('online'),

  /// A delivery a newer server names.
  unknown('');

  const ServiceDelivery(this.wire);
  final String wire;

  static ServiceDelivery? of(String? wire) => wire == null
      ? null
      : values.firstWhere((d) => d != unknown && d.wire == wire, orElse: () => unknown);
}

/// How a person joins a class or a course of the service (`services.session_join`, 1257); null follows the business's
/// `sessions.join_mode`.
enum ServiceJoin {
  /// A place is booked.
  direct('direct'),

  /// A request is sent, which the business accepts or declines.
  request('request'),

  /// A way a newer server names: shown as not known, never written.
  unknown('');

  const ServiceJoin(this.wire);
  final String wire;

  /// The way [wire] names; null when the service sets none.
  static ServiceJoin? of(String? wire) => wire == null
      ? null
      : values.firstWhere((j) => j != unknown && j.wire == wire, orElse: () => unknown);
}

/// The session columns of a service.
@immutable
class ServiceSessionFacts {
  const ServiceSessionFacts({
    this.offeredAs,
    this.usualCapacity,
    this.level = '',
    this.roomKind = '',
    this.delivery,
    this.ruleOverrides = const {},
    this.appointment = AppointmentTimes.business,
    this.join,
  });

  static const none = ServiceSessionFacts();

  /// The bound 1065 checks on `services.usual_capacity`.
  static const int maxUsualCapacity = 1000;

  /// The bound 1065 checks on `services.level` and `services.room_kind`.
  static const int labelMaxLength = 40;

  factory ServiceSessionFacts.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'services');
    return ServiceSessionFacts(
      offeredAs: ServiceOffer.of(r.stringOrNull('offered_as')),
      usualCapacity: r.intOrNull('usual_capacity'),
      level: r.stringOr('level'),
      roomKind: r.stringOr('room_kind'),
      delivery: ServiceDelivery.of(r.stringOrNull('delivery')),
      join: ServiceJoin.of(r.stringOrNull('session_join')),
      appointment: AppointmentTimes(
        bufferBefore: r.intOrNull(AppointmentTimes.bufferBeforeColumn),
        bufferAfter: r.intOrNull(AppointmentTimes.bufferAfterColumn),
        step: r.intOrNull(AppointmentTimes.stepColumn),
        depositPercent: r.intOrNull(AppointmentTimes.depositColumn),
      ),
      ruleOverrides: {
        for (final c in ruleColumns)
          if (row[c] case final Object v) c: v,
      },
    );
  }

  /// null: not offered as a session.
  final ServiceOffer? offeredAs;
  final int? usualCapacity;

  /// '' = none.
  final String level;

  /// '' = any room.
  final String roomKind;
  final ServiceDelivery? delivery;

  bool get offered => offeredAs != null;

  /// Whether clients book a time of their own for it.
  bool get byAppointment => offeredAs == ServiceOffer.appointment;

  /// Whether it is given online, so that it needs no room.
  bool get online => delivery == ServiceDelivery.online;

  /// How its classes or courses are joined; null follows the business. An appointment is always booked.
  final ServiceJoin? join;

  /// Whether a way to join applies: a class or a course (an appointment is a time picked, never requested).
  bool get joinable => offeredAs == ServiceOffer.klass || offeredAs == ServiceOffer.course;

  /// #3637 -- an appointment's buffers and the step of its free times, where the service sets its own.
  final AppointmentTimes appointment;

  /// The booking rules this service sets for itself (1078), as stored; a column left out follows the business's
  /// `sessions.*` setting. Read here so the export writes them; edited by the session settings, never by [toRow].
  final Map<String, Object> ruleOverrides;

  /// The column of public.services with the hours before the start up to which a place is given up without owing it.
  static const cancelHoursColumn = 'session_cancel_hours';

  /// The service's own hours up to which a place is given up without owing it; null follows the business's setting.
  int? get cancelHours => switch (ruleOverrides[cancelHoursColumn]) {
    final num hours => hours.toInt(),
    _ => null,
  };

  /// The columns of public.services that override a booking rule (1078).
  static const ruleColumns = [
    'session_opens_days', 'session_closes_minutes', cancelHoursColumn, 'session_late_cost', 'session_no_show_cost',
    'session_max_places', 'session_waiting_list', 'session_promote_until_minutes', 'session_min_participants',
  ];

  /// The columns of public.services (1065); '' is stored as null. An unknown value is never written: the row keeps its own.
  Map<String, Object?> toRow() => {
        if (offeredAs != ServiceOffer.unknown) 'offered_as': offeredAs?.wire,
        'usual_capacity': offered ? usualCapacity : null,
        'level': offered && level.trim().isNotEmpty ? level.trim() : null,
        'room_kind': offered && roomKind.trim().isNotEmpty ? roomKind.trim() : null,
        if (delivery != ServiceDelivery.unknown) 'delivery': offered ? delivery?.wire : null,
        // an appointment's own times; another way of offering keeps none, one this app does not know keeps its own
        if (offeredAs != ServiceOffer.unknown)
          ...(offeredAs == ServiceOffer.appointment ? appointment : AppointmentTimes.business).toRow(),
        // a class's or a course's way to join; another way of offering keeps none, one this app does not know keeps its own
        if (offeredAs != ServiceOffer.unknown && join != ServiceJoin.unknown) 'session_join': joinable ? join?.wire : null,
      };

  @override
  bool operator ==(Object other) =>
      other is ServiceSessionFacts &&
      other.offeredAs == offeredAs &&
      other.usualCapacity == usualCapacity &&
      other.level == level &&
      other.roomKind == roomKind &&
      other.delivery == delivery &&
      other.appointment == appointment &&
      other.join == join &&
      other.ruleOverrides.length == ruleOverrides.length &&
      ruleOverrides.entries.every((e) => other.ruleOverrides[e.key] == e.value);

  @override
  int get hashCode =>
      Object.hash(offeredAs, usualCapacity, level, roomKind, delivery, appointment, join, ruleOverrides.length);
}

/// #3637 -- the minutes an appointment of a service keeps free before and after it, and the step between two free times
/// offered (`services.session_buffer_*`, `session_step_minutes`), and the share of its price asked as a deposit
/// (`session_deposit_percent`); null follows the business's `sessions.appointment_*`.
@immutable
class AppointmentTimes {
  const AppointmentTimes({this.bufferBefore, this.bufferAfter, this.step, this.depositPercent});

  /// Every value follows the business.
  static const business = AppointmentTimes();

  static const bufferBeforeColumn = 'session_buffer_before_minutes';
  static const bufferAfterColumn = 'session_buffer_after_minutes';
  static const stepColumn = 'session_step_minutes';
  static const depositColumn = 'session_deposit_percent';

  /// The bounds the server checks on a buffer and on a step.
  static const int maxBuffer = 240;
  static const int minStep = 5;
  static const int maxStep = 240;

  /// A deposit is a share of the price, in percent.
  static const int maxDepositPercent = 100;

  final int? bufferBefore;
  final int? bufferAfter;
  final int? step;
  final int? depositPercent;

  /// Each value inside the server's bounds (an unset value is).
  bool get valid =>
      (bufferBefore == null || (bufferBefore! >= 0 && bufferBefore! <= maxBuffer)) &&
      (bufferAfter == null || (bufferAfter! >= 0 && bufferAfter! <= maxBuffer)) &&
      (step == null || (step! >= minStep && step! <= maxStep)) &&
      (depositPercent == null || (depositPercent! >= 0 && depositPercent! <= maxDepositPercent));

  Map<String, Object?> toRow() =>
      {bufferBeforeColumn: bufferBefore, bufferAfterColumn: bufferAfter, stepColumn: step, depositColumn: depositPercent};

  @override
  bool operator ==(Object other) =>
      other is AppointmentTimes &&
      other.bufferBefore == bufferBefore &&
      other.bufferAfter == bufferAfter &&
      other.step == step &&
      other.depositPercent == depositPercent;

  @override
  int get hashCode => Object.hash(bufferBefore, bufferAfter, step, depositPercent);
}
