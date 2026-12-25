// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How full the classes held in an exact period were and who came, as `kpi_sessions` answers it: one answer for the five
// figures of kpi_classes.dart, whole and cut into parts. Every figure is what stands above and what stands below the
// line, so a page can add parts up without losing anything; nothing below the line is "none", never 0.
//
// A teacher with too few customers is never answered alone: such teachers stand together as "others". Pure Dart.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_classes.dart';
import 'kpi_contract.dart';

/// What the figures on classes can be cut or filtered by. The names are the server's.
enum SessionKpiDimension { service, room, weekday, hour, practitioner }

/// One question on the classes held: how they are cut, and which of them are asked for.
class SessionKpiQuery {
  const SessionKpiQuery({this.cut, this.filterBy, this.filterValue})
    : assert((filterBy == null) == (filterValue == null), 'a filter is a dimension and one of its values');

  /// The server function that answers it.
  static const function = 'kpi_sessions';

  /// The filter value of the classes that take place in no room.
  static const noRoom = 'none';

  /// The filter value of the teachers who stand together because their groups are too small.
  static const others = 'others';

  final SessionKpiDimension? cut;
  final SessionKpiDimension? filterBy;

  /// The key of one part: an id, a day of the week from 1 for Monday, an hour, [noRoom] or [others].
  final String? filterValue;

  /// What tells two questions about the same period apart.
  String get identity => [cut?.name, filterBy?.name, filterValue].join('/');

  /// The question as the batch sends it.
  Map<String, Object?> toJson() => {
    if (cut != null) 'cut': cut!.name,
    if (filterBy != null) 'filter_by': filterBy!.name,
    if (filterValue != null) 'filter_value': filterValue,
  };
}

/// The five figures of one group of classes.
class SessionKpiFigures {
  const SessionKpiFigures({required this.sessions, required this.amounts});

  /// How many classes were held.
  final int sessions;

  /// Above and below the line, by the id of the figure.
  final Map<String, ({int numerator, int denominator})> amounts;

  /// A share from 0 to 1, above 1 where more people came than there were places; null for "none" and for a count.
  double? ratioOf(String kpiId) {
    final a = amounts[kpiId];
    if (a == null || kpiDefinitionOf(kpiId)?.aggregation != KpiAggregation.ratioOfSums) return null;
    return ratioOfSums([a]);
  }

  /// A number of people; null for "none" and for a share.
  int? countOf(String kpiId) {
    final a = amounts[kpiId];
    if (a == null || a.denominator == 0 || kpiDefinitionOf(kpiId)?.aggregation != KpiAggregation.sum) return null;
    return a.numerator;
  }
}

/// One part of a cut.
class SessionKpiPart {
  const SessionKpiPart({required this.key, required this.name, required this.figures});

  /// What a filter names the part by.
  final String key;

  /// The name of the service, the room or the teacher; empty for a day, an hour and the classes in no room.
  final String name;
  final SessionKpiFigures figures;
}

/// What `kpi_sessions` answered, typed.
class SessionsHeldKpi {
  const SessionsHeldKpi({
    required this.from,
    required this.to,
    required this.cut,
    required this.whole,
    required this.parts,
    required this.others,
    required this.partsOverlap,
    required this.quality,
    required this.reasons,
    required this.computedAt,
  });

  final DateTime from;
  final DateTime to;
  final SessionKpiDimension? cut;

  /// The whole of what was asked; null when the group asked for is too small to be answered.
  final SessionKpiFigures? whole;
  final List<SessionKpiPart> parts;

  /// The teachers whose groups are too small, together.
  final SessionKpiFigures? others;

  /// Whether a class stands in more than one part, given by two teachers: the parts then add up to more than the whole.
  final bool partsOverlap;
  final Set<KpiQuality> quality;

  /// Machine reasons behind [quality] (`nothing_offered`, `attendance_open`, …).
  final List<String> reasons;
  final DateTime computedAt;
}

/// The ids of the figures one answer holds.
const _heldKpiIds = [fillRateKpiId, attendanceKpiId, noShowsKpiId, lateCancellationsKpiId, waitingLengthKpiId];

/// Parses one answer. A figure that is missing or below 0 refuses the answer: it is never read as 0.
SessionsHeldKpi sessionsHeldFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_sessions');
  final others = r.objectOrNull('others');
  return SessionsHeldKpi(
    from: r.dateTime('from'),
    to: r.dateTime('to'),
    cut: SessionKpiDimension.values.asNameMap()[r.stringOrNull('cut')],
    whole: r.raw('sessions') == null ? null : _figuresOf(r),
    parts: [
      for (final p in r.listOrAbsent('parts').map((p) => JsonReader.of(p, context: 'kpi_sessions part')))
        SessionKpiPart(key: p.string('key'), name: p.stringOr('name'), figures: _figuresOf(p)),
    ],
    others: others == null ? null : _figuresOf(others),
    partsOverlap: r.boolOr('parts_overlap', fallback: false),
    quality: {
      for (final q in r.strings('quality')) kpiQualityOf(q) ?? KpiQuality.unavailable,
      if (r.raw('sessions') == null) KpiQuality.unavailable,
    },
    reasons: r.strings('reasons').toList(),
    computedAt: r.dateTime('computed_at'),
  );
}

/// The figures of the whole, of a part or of the others: the same shape in all three.
SessionKpiFigures _figuresOf(JsonReader r) {
  final figures = JsonReader.of(r.raw('figures'), context: 'kpi_sessions figures');
  return SessionKpiFigures(
    sessions: _count(r, 'sessions'),
    amounts: {for (final id in _heldKpiIds) id: _amountOf(JsonReader.of(figures.raw(id), context: 'kpi_sessions $id'))},
  );
}

/// One figure's two numbers.
({int numerator, int denominator}) _amountOf(JsonReader r) =>
    (numerator: _count(r, 'numerator'), denominator: _count(r, 'denominator'));

/// A number of classes, places or people.
int _count(JsonReader r, String key) {
  final n = r.integer(key);
  if (n < 0) throw FormatException('A count of classes is below 0: $key');
  return n;
}
