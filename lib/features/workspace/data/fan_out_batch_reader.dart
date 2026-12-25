// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/pg_code.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/bi_batch.dart';
import '../domain/bi_windowed_figure.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_session_sales.dart';
import '../domain/kpi_sessions.dart';

/// Reads the whole answer of one function for whole months, on its own.
typedef WindowedFigureReader = Future<Object> Function(
  BiWindowedFigure figure,
  String workspaceId, {
  required String fromMonth,
  required String toMonth,
});

/// Reads the five figures of the classes that start in `[from, to)`, on their own.
typedef SessionFiguresReader = Future<SessionsHeldKpi> Function(
  String workspaceId, {
  required DateTime from,
  required DateTime to,
  required SessionKpiQuery query,
});

/// Reads the three amounts of the classes in `[from, to)`, on their own.
typedef SessionSalesReader = Future<SessionSalesKpi> Function(
  String workspaceId, {
  required DateTime from,
  required DateTime to,
  required SessionKpiQuery query,
});

/// The batch for readers that only know one figure at a time: each request
/// is asked on its own, a failure is that request's alone, a refusal refuses
/// the batch. No snapshot guarantee — only the server's batch has one.
class FanOutBatchReader implements KpiBatchReader {
  const FanOutBatchReader(this._seat, [this._finance, this._windowed, this._sessions, this._sales]);

  final KpiRepository _seat;
  final FinanceKpiRepository? _finance;
  final WindowedFigureReader? _windowed;
  final SessionFiguresReader? _sessions;
  final SessionSalesReader? _sales;

  @override
  Future<List<BiBatchEntry>> read(
    String workspaceId,
    List<BiBatchRequest> requests,
  ) => Future.wait([for (final r in requests) _one(workspaceId, r)]);

  Future<BiBatchEntry> _one(String workspaceId, BiBatchRequest r) async {
    try {
      if (r.metricId == 'capacity.seat_utilisation') {
        final k = await _seat.seatCapacity(
          workspaceId,
          from: r.from!,
          to: r.to!,
          levelId: r.levelId,
        );
        return BiBatchEntry.seat(r.key, k);
      }
      if (r.sessions case final query?) {
        final read = isSessionSalesKpi(r.metricId) ? _sales : _sessions;
        if (read != null) {
          return BiBatchEntry.windowed(r.key, await read(workspaceId, from: r.from!, to: r.to!, query: query));
        }
        return BiBatchEntry.failed(r.key, code: PgCode.featureNotSupported, message: 'not available here yet');
      }
      if ((r.figure, _windowed) case (final figure?, final windowed?)) {
        final k = await windowed(
          figure,
          workspaceId,
          fromMonth: r.fromMonth!,
          toMonth: r.toMonth!,
        );
        return BiBatchEntry.windowed(r.key, k);
      }
      final finance = _finance;
      if (r.figure != null || finance == null) {
        return BiBatchEntry.failed(
          r.key,
          code: PgCode.featureNotSupported,
          message: 'no reader for ${r.metricId}',
        );
      }
      final k = await finance.summary(
        workspaceId,
        fromMonth: r.fromMonth!,
        toMonth: r.toMonth!,
      );
      return BiBatchEntry.finance(r.key, k);
    } on KpiForbidden {
      rethrow;
    } on Exception catch (e, st) {
      TraceLogger.instance.error(
        'workspace',
        'a KPI request of a batch failed',
        error: e,
        stackTrace: st,
      );
      return BiBatchEntry.failed(r.key, message: e is KpiUnavailable ? e.reason : '$e');
    }
  }
}
