// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures on the classes held, as the app asks for them and reads them: the exact days travel, nothing to divide by
// is "none" and never 0, a group too small stays withheld, and an answer the app cannot trust is refused whole. The
// Demo says that they are not available there yet.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/data/fan_out_batch_reader.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter_test/flutter_test.dart';

/// The five figures of a group of classes as the server writes them.
Map<String, Object?> _group(int sessions, {required int offered, required int taken, int came = 0, int notCome = 0}) => {
  'sessions': sessions,
  'figures': {
    'sessions.fill_rate': {'numerator': taken, 'denominator': offered},
    'sessions.attendance': {'numerator': came, 'denominator': came + notCome},
    'sessions.no_shows': {'numerator': notCome, 'denominator': sessions},
    'sessions.late_cancellations': {'numerator': taken - came - notCome, 'denominator': sessions},
    'sessions.waiting_length': {'numerator': 0, 'denominator': sessions},
  },
};

/// The answer of the reference week, cut by service.
Map<String, Object?> _week() => {
  'kpi': 'sessions.held',
  'version': 1,
  'from': '2026-11-01T23:00:00Z',
  'to': '2026-11-08T23:00:00Z',
  'timezone': 'Europe/Paris',
  'cut': 'service',
  ..._group(5, offered: 52, taken: 39, came: 36, notCome: 2),
  'parts': [
    {'key': 'p', 'name': 'Pilates', ..._group(2, offered: 18, taken: 16, came: 15, notCome: 1)},
    {'key': 'y', 'name': 'Yoga', ..._group(3, offered: 34, taken: 23, came: 21, notCome: 1)},
  ],
  'others': null,
  'parts_overlap': false,
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': '2026-12-24T10:00:00Z',
};

final _request = BiBatchRequest.sessions(
  key: 'k',
  from: DateTime.utc(2026, 11, 1, 23),
  to: DateTime.utc(2026, 11, 8, 23),
  query: const SessionKpiQuery(
    cut: SessionKpiDimension.weekday,
    filterBy: SessionKpiDimension.room,
    filterValue: SessionKpiQuery.noRoom,
  ),
);

/// A seat reader nobody asks here.
class _NoSeats implements KpiRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('no seat figure is asked for');
}

void main() {
  test('the exact days, the cut and the filter travel, and the function is named', () {
    expect(_request.toJson(), {
      'request_key': 'k',
      'metric_id': fillRateKpiId,
      'function': 'kpi_sessions',
      'cut': 'weekday',
      'filter_by': 'room',
      'filter_value': 'none',
      'metric_version': 1,
      'from': '2026-11-01T23:00:00.000Z',
      'to': '2026-11-08T23:00:00.000Z',
    });
  });

  test('the same days asked another way are another question', () {
    final whole = BiBatchRequest.sessions(key: 'k', from: _request.from!, to: _request.to!);
    final seats = BiBatchRequest.capacity(key: 'k', from: _request.from!, to: _request.to!);
    expect({_request.identity, whole.identity, seats.identity}, hasLength(3));
    expect(_request.withKey('other').identity, _request.identity);
    expect(_request.withKey('other').toJson()['cut'], 'weekday');
  });

  test('the week is read whole and in parts that add up', () {
    final k = sessionsHeldFromJson(_week());
    expect(k.whole!.sessions, 5);
    expect(k.whole!.ratioOf(fillRateKpiId), 0.75);
    expect(k.whole!.ratioOf(attendanceKpiId), 36 / 38);
    expect(k.whole!.countOf(noShowsKpiId), 2);
    expect(k.whole!.countOf(lateCancellationsKpiId), 1);
    expect(k.whole!.countOf(waitingLengthKpiId), 0, reason: 'nobody waited: that is a 0 that was counted');
    expect(k.cut, SessionKpiDimension.service);
    expect([for (final p in k.parts) p.name], ['Pilates', 'Yoga']);
    expect(ratioOfSums([for (final p in k.parts) p.figures.amounts[fillRateKpiId]!]), 0.75);
    expect(k.whole!.countOf(fillRateKpiId), isNull, reason: 'a share is no count');
    expect(k.whole!.ratioOf(noShowsKpiId), isNull, reason: 'a count is no share');
  });

  test('nothing offered is none, not 0', () {
    final k = sessionsHeldFromJson({
      ..._week(),
      ..._group(0, offered: 0, taken: 0),
      'parts': const <Object>[],
      'quality': ['not_applicable'],
      'reasons': ['nothing_offered'],
    });
    expect(k.whole!.ratioOf(fillRateKpiId), isNull);
    expect(k.whole!.ratioOf(attendanceKpiId), isNull);
    expect(k.whole!.countOf(noShowsKpiId), isNull);
    expect(k.quality, {KpiQuality.notApplicable});
  });

  test('a group too small has no figure, and the others stand together', () {
    final withheld = sessionsHeldFromJson({
      ..._week(),
      'sessions': null,
      'figures': const <String, Object?>{},
      'parts': const <Object>[],
      'quality': ['unavailable'],
      'reasons': ['group_too_small'],
    });
    expect(withheld.whole, isNull);
    expect(withheld.quality, {KpiQuality.unavailable});
    final together = sessionsHeldFromJson({..._week(), 'cut': 'practitioner', 'others': _group(2, offered: 20, taken: 8, came: 8)});
    expect(together.others!.ratioOf(fillRateKpiId), 0.4);
  });

  test('a figure that is missing or below 0 refuses the answer', () {
    expect(() => sessionsHeldFromJson({..._week(), 'figures': const <String, Object?>{}}), throwsA(isA<JsonShapeException>()));
    expect(() => sessionsHeldFromJson({..._week(), ..._group(1, offered: 5, taken: -1)}), throwsFormatException);
  });

  test('the batch hands the answer on typed, and refuses one that dates the classes otherwise', () {
    final d = kpiDefinitionOf(fillRateKpiId)!;
    final raw = {
      'metric_version': d.version,
      'unit': d.unit,
      'date_basis': 'session_time',
      'coverage': d.coverage.wire,
      'ok': true,
      'result': _week(),
    };
    expect(biBatchEntryFromJson(_request, raw).figure, isA<SessionsHeldKpi>());
    expect(biBatchEntryFromJson(_request, {...raw, 'date_basis': 'reservation_time'}).code, BiBatchEntry.incompatibleCode);
    expect(biBatchEntryFromJson(_request, {'ok': false, 'code': PgCode.featureNotSupported}).ok, isFalse);
  });

  test('the Demo answers that they are not available there yet', () async {
    final entry = (await FanOutBatchReader(_NoSeats()).read('w', [_request])).single;
    expect(entry.ok, isFalse);
    expect(entry.code, PgCode.featureNotSupported);
    expect(entry.message, 'not available here yet');
  });
}
