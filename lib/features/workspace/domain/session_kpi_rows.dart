// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows behind the figures of the classes: the classes of the five figures, the documents, payments and places of the
// three amounts. A list comes in pages, each naming where the next one begins. Pure Dart.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'bi_query.dart';
import 'kpi_classes.dart';
import 'kpi_session_sales.dart';

/// One row behind a figure.
sealed class SessionFigureRow {
  const SessionFigureRow({required this.at, required this.service, required this.sessionId});

  final DateTime at;

  /// The name of the service; empty where the row is of no single one.
  final String service;

  /// The class the row belongs to; null when it is of none, or of several.
  final String? sessionId;
}

/// What the teachers of a class earn for it together, in the currency of the fee.
typedef SessionClassFee = ({int minor, String currency});

/// One class held.
class SessionHeldRow extends SessionFigureRow {
  const SessionHeldRow({
    required super.at,
    required super.service,
    required super.sessionId,
    required this.room,
    required this.offered,
    required this.taken,
    required this.came,
    required this.notCome,
    required this.attendanceOpen,
    required this.lateCancellations,
    required this.waiting,
    required this.teachers,
    required this.teachersWithheld,
    this.endsAt,
    this.fee,
  });

  /// When it ended; null when the answer does not say.
  final DateTime? endsAt;

  final String room;
  final int offered;
  final int taken;
  final int came;
  final int notCome;

  /// How many people nobody has marked yet.
  final int attendanceOpen;
  final int lateCancellations;
  final int waiting;

  /// Who gave it; empty for a reader who may not see people.
  final List<({String id, String name})> teachers;

  /// Whether a teacher is left out because the group is too small.
  final bool teachersWithheld;

  /// The fee of the class; null when the answer has none: nothing agreed, not known yet, or not for this reader.
  final SessionClassFee? fee;

  /// The same class with [teachers] in the place of its own.
  SessionHeldRow withTeachers(List<({String id, String name})> teachers) => SessionHeldRow(
    at: at,
    service: service,
    sessionId: sessionId,
    room: room,
    offered: offered,
    taken: taken,
    came: came,
    notCome: notCome,
    attendanceOpen: attendanceOpen,
    lateCancellations: lateCancellations,
    waiting: waiting,
    teachers: teachers,
    teachersWithheld: teachersWithheld,
    endsAt: endsAt,
    fee: fee,
  );

  /// What the class adds to the figure [metricId]: above and below the line, 0 below for a count.
  ({int above, int below}) partOf(String metricId) => switch (metricId) {
    fillRateKpiId => (above: taken, below: offered),
    attendanceKpiId => (above: came, below: came + notCome),
    noShowsKpiId => (above: notCome, below: 0),
    lateCancellationsKpiId => (above: lateCancellations, below: 0),
    _ => (above: waiting, below: 0),
  };
}

/// What was sold, by the server's names; [unknown] is a word this app does not know.
enum SessionSaleKind { pass, place, course, appointment, membership, unknown }

/// One document, payment or used place.
class SessionSaleRow extends SessionFigureRow {
  const SessionSaleRow({
    required super.at,
    required super.service,
    required super.sessionId,
    required this.kind,
    required this.amountMinor,
    required this.currency,
    required this.number,
    required this.open,
    required this.dayOnly,
  });

  final SessionSaleKind kind;
  final int amountMinor;
  final String currency;

  /// The number of the document, where there is one.
  final String? number;

  /// Whether the amount is not settled yet.
  final bool open;

  /// Whether only the day may be said: the row stands for a teacher with few customers.
  final bool dayOnly;
}

/// Where the fees of [classes] stand among [rows], by the index of the row each one follows: the last of the class's
/// rows at its start. What was put back on a later day is a row of that day and has no fee of its own.
Map<int, SessionClassFee> feesAfterRows(List<SessionFigureRow> rows, Iterable<SessionHeldRow> classes) {
  final last = <String, int>{};
  final byId = {for (final c in classes) if (c.fee != null) c.sessionId: c};
  for (final (i, row) in rows.indexed) {
    if (byId[row.sessionId] case final held? when held.at.isAtSameMomentAs(row.at)) last[held.sessionId!] = i;
  }
  return {for (final MapEntry(key: id, value: i) in last.entries) i: byId[id]!.fee!};
}

/// One page of rows. [next] is where the following page begins, in the server's own terms; null at the end.
class SessionRowsPage {
  const SessionRowsPage({required this.rows, required this.next, required this.withheld});

  final List<SessionFigureRow> rows;
  final Object? next;

  /// The group is too small to be shown row by row.
  final bool withheld;
}

/// Reads the rows behind the figure [metricId] of the classes in `[from, to)`, narrowed to [filter], from [after] on.
abstract class SessionRowsRepository {
  /// Throws a `KpiForbidden` when the reader may not see them and a `KpiUnavailable` when they could not be read.
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  });
}

/// Reads one page for [metricId]. A number that is missing refuses the page: it is never read as 0.
SessionRowsPage sessionRowsFromJson(Map<String, Object?> json, String metricId) {
  final r = JsonReader(json, context: 'session rows');
  final read = isSessionSalesKpi(metricId) ? _sale : _held;
  return SessionRowsPage(
    rows: [for (final row in r.listOrAbsent('rows')) read(JsonReader.of(row, context: 'session row'))],
    next: r.raw('next'),
    withheld: r.boolOr('withheld', fallback: false),
  );
}

SessionHeldRow _held(JsonReader r) => SessionHeldRow(
  at: r.dateTime('starts_at'),
  service: r.stringOr('service'),
  sessionId: r.string('session_id'),
  room: r.stringOr('room'),
  offered: r.integer('offered'),
  taken: r.integer('taken'),
  came: r.integer('came'),
  notCome: r.integer('not_come'),
  attendanceOpen: r.integer('attendance_open'),
  lateCancellations: r.integer('late_cancellations'),
  waiting: r.integer('waiting'),
  teachers: [
    for (final t in r.listOrAbsent('teachers').map((t) => JsonReader.of(t, context: 'session row teacher')))
      (id: t.stringOr('id'), name: t.stringOr('name')),
  ],
  teachersWithheld: r.boolOr('teachers_withheld', fallback: false),
  endsAt: r.dateTimeOrNull('ends_at'),
  fee: switch (r.raw('fee')) {
    null => null,
    final Object fee => _fee(JsonReader.of(fee, context: 'session row fee')),
  },
);

/// The fee of a class as the server writes it; an amount without a number or a currency refuses the page.
SessionClassFee _fee(JsonReader r) => (minor: r.integer('amount_minor'), currency: r.string('currency'));

SessionSaleRow _sale(JsonReader r) => SessionSaleRow(
  at: r.dateTime('at'),
  service: r.stringOr('service'),
  sessionId: r.stringOrNull('session_id'),
  kind: SessionSaleKind.values.asNameMap()[r.stringOr('kind')] ?? SessionSaleKind.unknown,
  amountMinor: r.integer('amount_minor'),
  currency: r.string('currency'),
  number: r.stringOrNull('number'),
  open: r.boolOr('open', fallback: false),
  dayOnly: r.boolOr('day_only', fallback: false),
);
