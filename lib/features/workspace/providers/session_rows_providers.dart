// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows behind a figure of the classes, page after page.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/supabase_kpi_repository.dart';
import '../data/supabase_session_rows_repository.dart';
import '../domain/bi_class_scope.dart' show BiTeacherName;
import '../domain/bi_query.dart';
import '../domain/kpi_classes.dart' show fillRateKpiId;
import '../domain/kpi_contract.dart';
import '../domain/kpi_not_here.dart';
import '../domain/kpi_session_sales.dart';
import '../domain/session_kpi_rows.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import 'bi_providers.dart';
import 'bi_teacher_names.dart';
import 'kpi_providers.dart';
import 'workspace_providers.dart';

part 'session_rows_providers.g.dart';

/// Where the rows come from: the server that answers the figures. The Demo puts its own here; any other source of figures
/// has no rows, and every question says so.
@Riverpod(keepAlive: true)
SessionRowsRepository sessionRowsRepository(Ref ref) => switch (ref.watch(kpiRepositoryProvider)) {
  final SupabaseKpiRepository server => SupabaseSessionRowsRepository(server.client),
  _ => const _NoSessionRows(),
};

/// Answers every question for rows with "not here yet".
class _NoSessionRows implements SessionRowsRepository {
  const _NoSessionRows();

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async => throw const KpiNotHere();
}

/// Whose rows are asked for: the figure, its exact period and filter, and the currency an amount is in.
typedef SessionRowsQuestion = ({
  String workspaceId,
  String metricId,
  BiPeriod period,
  BiFigureFilter? filter,
  String? currency,
});

/// The rows read so far.
class SessionRowsRead {
  const SessionRowsRead({
    required this.rows,
    this.next,
    this.withheld = false,
    this.reading = false,
    this.failure,
    this.fees = const {},
  });

  final List<SessionFigureRow> rows;

  /// Where the next page begins; null when all rows are here.
  final Object? next;

  /// The group is too small to be shown row by row.
  final bool withheld;

  /// Whether the next page is on its way.
  final bool reading;

  /// Why the next page could not be read; the rows before it stay.
  final Object? failure;

  /// The fee of a class, by the index of the row it stands behind; empty for whoever may not read the fees.
  final Map<int, SessionClassFee> fees;
}

/// The fees of the classes one question on the worth names. They come with the classes held, which have one row for each
/// class where its worth has one for every place, and are read as far as the rows reach.
class _ClassFees {
  _ClassFees(this._repository, this._question);

  final SessionRowsRepository _repository;
  final SessionRowsQuestion _question;

  /// The classes read so far, in the order of time.
  final _classes = <SessionHeldRow>[];
  Object? _next;
  var _ended = false;

  /// Reads on until every class of [rows] is here, and answers where the fees stand among them. A failure is the page's own,
  /// so that no fee is ever left out unsaid.
  Future<Map<int, SessionClassFee>> among(List<SessionFigureRow> rows) async {
    final named = [for (final r in rows) if (r.sessionId != null) r.at];
    if (named.isEmpty) return const {};
    final last = named.reduce((a, b) => a.isAfter(b) ? a : b);
    final window = biInterval(_question.period);
    while (!_ended && (_classes.isEmpty || !_classes.last.at.isAfter(last))) {
      final page = await _repository.page(
        _question.workspaceId,
        fillRateKpiId,
        from: window.from,
        to: window.to,
        filter: _question.filter,
        after: _next,
      );
      _classes.addAll(page.rows.whereType());
      _next = page.next;
      _ended = page.next == null;
    }
    return feesAfterRows(rows, _classes);
  }
}

/// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.
@Riverpod(retry: biRetry)
class SessionRows extends _$SessionRows {
  @override
  Future<SessionRowsRead> build(SessionRowsQuestion question) {
    // before anything can refuse: a refusal ends the page on its way too
    _built++;
    watchReaderRights(ref);
    ref.watch(sessionRowsRepositoryProvider);
    final rights = ref.watch(myPermissionsProvider);
    final sales = isSessionSalesKpi(question.metricId);
    final people = question.metricId == sessionsValueKpiId || question.filter?.by == biTeacherDimension;
    if ((sales && !rights.contains(WorkspacePermission.viewFinances)) ||
        (people && !rights.contains(WorkspacePermission.viewPersonalData))) {
      throw const KpiForbidden();
    }
    _names = ref.watch(biTeacherNamesShownProvider(question.workspaceId).future);
    // the server decides; whoever it would refuse is not asked for
    final paid = ref.watch(
      enabledFeaturesSyncProvider.select(
        (on) => on.contains(WorkspaceFeature.sessionFreelanceFees) && on.contains(WorkspaceFeature.purchases),
      ),
    );
    _fees = question.metricId == sessionsValueKpiId && paid && rights.contains(WorkspacePermission.managePurchases)
        ? _ClassFees(ref.watch(sessionRowsRepositoryProvider), question)
        : null;
    return _from(null, const []);
  }

  /// How the rows name their teachers.
  late Future<BiTeacherName?> _names;

  /// Where the fees beside the worth come from; null when there are none to read.
  _ClassFees? _fees;

  /// How often the first page was asked: a page asked before the last time belongs to rows that are gone.
  var _built = 0;

  /// Reads the next page behind the rows already here; a failure keeps them. When the rows were read anew meanwhile (a
  /// right changed, filming began), the page is dropped: it may carry what these rows no longer show.
  Future<void> more() async {
    final now = state.value;
    if (state.isLoading || now == null || now.next == null || now.reading) return;
    final built = _built;
    state = AsyncData(SessionRowsRead(rows: now.rows, next: now.next, reading: true, fees: now.fees));
    final read = await AsyncValue.guard(() => _from(now.next, now.rows));
    if (!ref.mounted || built != _built) return;
    state = switch (read) {
      AsyncError(:final error) => AsyncData(SessionRowsRead(rows: now.rows, next: now.next, failure: error, fees: now.fees)),
      _ => read,
    };
  }

  /// [before] and the page from [after] on; a page with nothing in the question's currency is followed by the next one.
  Future<SessionRowsRead> _from(Object? after, List<SessionFigureRow> before) async {
    final window = biInterval(question.period);
    final fees = _fees;
    var next = after;
    while (true) {
      final page = await ref.read(sessionRowsRepositoryProvider).page(
        question.workspaceId,
        question.metricId,
        from: window.from,
        to: window.to,
        filter: question.filter,
        after: next,
      );
      final name = await _names;
      final own = [
        for (final row in page.rows)
          if (row is! SessionSaleRow || question.currency == null || row.currency == question.currency)
            biRowAsShown(row, name),
      ];
      if (own.isNotEmpty || page.next == null) {
        final rows = [...before, ...own];
        return SessionRowsRead(
          rows: rows,
          next: page.next,
          withheld: page.withheld,
          fees: await fees?.among(rows) ?? const {},
        );
      }
      next = page.next;
    }
  }
}
