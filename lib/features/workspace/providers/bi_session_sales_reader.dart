// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three amounts of the classes, as the analysis page reads them. One answer of the server holds all three, so the
// three cards share one read of the period (with the one it is compared with) and one of the evolution.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/retry.dart' show retryTransient;
import '../domain/bi_batch.dart';
import '../domain/bi_class_scope.dart';
import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_session_sales.dart';
import '../domain/kpi_sessions.dart';
import '../domain/session_sales_measure.dart';
import '../domain/workspace_permission.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'bi_session_reader.dart' show requireTeacherRight;
import 'bi_teacher_names.dart';
import 'kpi_providers.dart';
import 'workspace_providers.dart';

part 'bi_session_sales_reader.g.dart';

/// Refuses the amounts to a reader without the right to the finances, before anything is asked.
void _mayAsk(Ref ref, SessionKpiDimension? cut, BiFigureFilter? filter) {
  if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewFinances)) throw const KpiForbidden();
  requireTeacherRight(ref, cut, filter);
}

/// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
/// three cards.
@Riverpod(retry: biRetry)
Future<List<SessionSalesKpi>> biSessionSales(
  Ref ref,
  String workspaceId,
  BiPeriod period,
  BiPeriod? compared,
  SessionKpiDimension? cut, [
  BiFigureFilter? filter,
]) async {
  watchReaderRights(ref);
  final batch = ref.watch(biBatchReaderProvider);
  _mayAsk(ref, cut, filter);
  final names = ref.watch(biTeacherNamesShownProvider(workspaceId).future);
  final asked = [
    for (final (i, p) in [period, ?compared].indexed)
      BiBatchRequest.sessionSales(
        key: '$i',
        from: biInterval(p).from,
        to: biInterval(p).to,
        query: biClassQuery(filter, cut: cut),
      ),
  ];
  final entries = await retryTransient('bi_query_batch_v1', () => batch.read(workspaceId, asked));
  final name = await names;
  return [
    for (final e in entries)
      switch (e.figure) {
        final SessionSalesKpi k => biSalesAsShown(k, name),
        _ => throw e.toError(),
      },
  ];
}

/// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
/// three cards.
@Riverpod(retry: biRetry)
Future<List<BiBatchEntry>> biSessionSalesSeries(
  Ref ref,
  String workspaceId,
  BiPeriod end,
  int count, [
  BiFigureFilter? filter,
]) async {
  watchReaderRights(ref);
  _mayAsk(ref, null, filter);
  return biReadSeries(
    ref,
    workspaceId,
    end,
    count,
    (key, p) => BiBatchRequest.sessionSales(
      key: key,
      from: biInterval(p).from,
      to: biInterval(p).to,
      query: biClassQuery(filter),
    ),
  );
}

/// The amount [moduleId] over [period], against [compared], cut as [context] asks: the first currency, with every other
/// one beside it. A currency only the compared period has is shown too, without an amount for this one.
Future<BiResult> biSessionSalesResult(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiQueryContext context,
  BiPeriod period,
  BiPeriod? compared,
) async {
  final cut = SessionKpiDimension.values.asNameMap()[context.groupBy];
  final read = biSessionSalesProvider(workspaceId, period, compared, cut, context.filter);
  final answers = await biFreshRead(ref, read, read.future);
  final asked = (
    moduleId: moduleId,
    cut: cut,
    sort: context.sort,
    period: period,
    compared: compared,
    now: answers.first,
    then: compared == null ? null : answers.last,
  );
  final currencies = {for (final k in answers) for (final c in k.currencies) c.currency}.toList();
  return _inCurrency(asked, currencies.firstOrNull, [
    for (final c in currencies.skip(1)) _inCurrency(asked, c, const []),
  ]);
}

/// What one card asked, and the answers for its period and the one it is compared with.
typedef _Asked = ({
  String moduleId,
  SessionKpiDimension? cut,
  BiSort sort,
  BiPeriod period,
  BiPeriod? compared,
  SessionSalesKpi now,
  SessionSalesKpi? then,
});

/// The answer to [asked] in [currency], with [further] beside it.
BiResult _inCurrency(_Asked asked, String? currency, List<BiResult> further) {
  final then = asked.then;
  final current = asked.now.inCurrency(currency), before = then?.inCurrency(currency);
  BiRow row(String key, String? label, SessionSalesAmounts? a, SessionSalesAmounts? b) => BiRow(
    key: key,
    label: label,
    current: sessionSalesMeasure(asked.now, current, a, asked.moduleId),
    compared: then == null ? null : sessionSalesMeasure(then, before, b, asked.moduleId),
  );
  return BiResult(
    period: asked.period,
    comparedPeriod: asked.compared,
    total: row(BiRow.totalKey, null, current?.whole, before?.whole),
    // an answer cut only for the name of what it is narrowed to has no groups the page asked for
    groups: asked.cut == null ? const [] : _groups(asked, current?.parts ?? const [], before?.parts ?? const [], row),
    computedAt: asked.now.computedAt,
    currency: currency,
    further: further,
  );
}

/// The groups of [now] and [then], each made by [row]: days and hours in their own order, then as [asked] sorts them.
/// What is of no single group, and the teachers with few customers, stand after the others in every order.
List<BiRow> _groups(
  _Asked asked,
  List<SessionSalesPart> now,
  List<SessionSalesPart> then,
  BiRow Function(String key, String? label, SessionSalesAmounts? a, SessionSalesAmounts? b) row,
) {
  final parts = {for (final p in now) p.key: p}, past = {for (final p in then) p.key: p};
  final keys = {...parts.keys, ...past.keys}.toList();
  if (asked.cut == SessionKpiDimension.weekday || asked.cut == SessionKpiDimension.hour) {
    keys.sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
  }
  bool last(BiRow r) => r.key == sessionSalesNotAllocated || r.key == SessionKpiQuery.others;
  final rows = [for (final k in keys) row(k, (parts[k] ?? past[k])!.name, parts[k]?.amounts, past[k]?.amounts)];
  return [
    ...sortRows([...rows.where((r) => !last(r))], asked.sort, KpiAggregation.sum),
    ...rows.where(last),
  ];
}
