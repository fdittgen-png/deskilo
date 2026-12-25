// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The five figures of the classes held, as the analysis page reads them. One answer of the server holds all five, so
// the five cards share one read of the period (with the one it is compared with) and one of the evolution; a cut is one
// question however many parts it has.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/retry.dart' show retryTransient;
import '../domain/bi_batch.dart';
import '../domain/bi_class_scope.dart';
import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_sessions.dart';
import '../domain/session_measure.dart';
import '../domain/workspace_permission.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'bi_teacher_names.dart';
import 'kpi_providers.dart';
import 'workspace_providers.dart';

part 'bi_session_reader.g.dart';

/// Refuses what names a teacher to a reader who may not see people.
void requireTeacherRight(Ref ref, SessionKpiDimension? cut, BiFigureFilter? filter) {
  if (cut != SessionKpiDimension.practitioner && filter?.by != biTeacherDimension) return;
  if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData)) throw const KpiForbidden();
}

/// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for
/// the five cards. A cut by teacher and one teacher are refused before anything is asked when the reader may not see people; the server refuses it again.
@Riverpod(retry: biRetry)
Future<List<SessionsHeldKpi>> biSessionsHeld(
  Ref ref,
  String workspaceId,
  BiPeriod period,
  BiPeriod? compared,
  SessionKpiDimension? cut, [
  BiFigureFilter? filter,
]) async {
  watchReaderRights(ref);
  final batch = ref.watch(biBatchReaderProvider);
  requireTeacherRight(ref, cut, filter);
  final names = ref.watch(biTeacherNamesShownProvider(workspaceId).future);
  final asked = [
    for (final (i, p) in [period, ?compared].indexed)
      BiBatchRequest.sessions(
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
        final SessionsHeldKpi k => biHeldAsShown(k, name),
        _ => throw e.toError(),
      },
  ];
}

/// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the five
/// cards.
@Riverpod(retry: biRetry)
Future<List<BiBatchEntry>> biSessionsSeries(
  Ref ref,
  String workspaceId,
  BiPeriod end,
  int count, [
  BiFigureFilter? filter,
]) async {
  watchReaderRights(ref);
  requireTeacherRight(ref, null, filter);
  return biReadSeries(
    ref,
    workspaceId,
    end,
    count,
    (key, p) => BiBatchRequest.sessions(
      key: key,
      from: biInterval(p).from,
      to: biInterval(p).to,
      query: biClassQuery(filter),
    ),
  );
}

/// The module [moduleId] over [period], against [compared], cut as [context] asks.
Future<BiResult> biSessionResult(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiQueryContext context,
  BiPeriod period,
  BiPeriod? compared,
) async {
  final cut = SessionKpiDimension.values.asNameMap()[context.groupBy];
  final read = biSessionsHeldProvider(workspaceId, period, compared, cut, context.filter);
  final answers = await biFreshRead(ref, read, read.future);
  final now = answers.first, then = compared == null ? null : answers.last;
  BiRow row(String key, String? label, SessionKpiFigures? current, SessionKpiFigures? before) => BiRow(
    key: key,
    label: label,
    current: sessionMeasure(now, current, moduleId),
    compared: then == null ? null : sessionMeasure(then, before, moduleId),
  );
  final parts = {for (final p in now.parts) p.key: p};
  final past = {for (final p in then?.parts ?? const <SessionKpiPart>[]) p.key: p};
  // cut only for the name of what it is narrowed to: the page asked for no groups
  final keys = [if (cut != null) ...parts.keys, if (cut != null) ...past.keys.where((k) => !parts.containsKey(k))];
  if (cut == SessionKpiDimension.weekday || cut == SessionKpiDimension.hour) {
    keys.sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
  }
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: row(BiRow.totalKey, null, now.whole, then?.whole),
    groups: [
      ...sortRows(
        [for (final k in keys) row(k, (parts[k] ?? past[k])!.name, parts[k]?.figures, past[k]?.figures)],
        context.sort,
        kpiDefinitionOf(moduleId)!.aggregation,
      ),
      if (cut != null && (now.others != null || then?.others != null))
        row(SessionKpiQuery.others, null, now.others, then?.others),
    ],
    computedAt: now.computedAt,
  );
}
