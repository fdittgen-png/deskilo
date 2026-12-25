// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The five figures of the classes held, as the analysis page reads them. One answer of the server holds all five, so
// the five cards share one read of the period (with the one it is compared with) and one of the evolution; a cut is one
// question however many parts it has.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/retry.dart' show retryTransient;
import '../domain/bi_batch.dart';
import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_classes.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_sessions.dart';
import '../domain/workspace_permission.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'kpi_providers.dart';
import 'workspace_providers.dart';

part 'bi_session_reader.g.dart';

/// What stands behind a measure on classes: the whole answer, and the figures of the group of the row.
class SessionMeasure {
  const SessionMeasure(this.answer, this.figures);

  final SessionsHeldKpi answer;

  /// Null for a group the answer does not have.
  final SessionKpiFigures? figures;
}

/// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
/// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.
@Riverpod(retry: biRetry)
Future<List<SessionsHeldKpi>> biSessionsHeld(
  Ref ref,
  String workspaceId,
  BiPeriod period,
  BiPeriod? compared,
  SessionKpiDimension? cut,
) async {
  watchReaderRights(ref);
  final batch = ref.watch(biBatchReaderProvider);
  if (cut == SessionKpiDimension.practitioner &&
      !ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData)) {
    throw const KpiForbidden();
  }
  final asked = [
    for (final (i, p) in [period, ?compared].indexed)
      BiBatchRequest.sessions(
        key: '$i',
        from: biInterval(p).from,
        to: biInterval(p).to,
        query: SessionKpiQuery(cut: cut),
      ),
  ];
  final entries = await retryTransient('bi_query_batch_v1', () => batch.read(workspaceId, asked));
  return [
    for (final e in entries)
      switch (e.figure) {
        final SessionsHeldKpi k => k,
        _ => throw e.toError(),
      },
  ];
}

/// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.
@Riverpod(retry: biRetry)
Future<List<BiBatchEntry>> biSessionsSeries(Ref ref, String workspaceId, BiPeriod end, int count) {
  watchReaderRights(ref);
  return biReadSeries(
    ref,
    workspaceId,
    end,
    count,
    (key, p) => BiBatchRequest.sessions(key: key, from: biInterval(p).from, to: biInterval(p).to),
  );
}

/// The figure [moduleId] of [figures], a group of [k] or its whole. With nothing below the line there is no figure, which
/// is not 0. Attendance nobody marked leaves only the figures on attendance unfinished.
BiMeasure sessionMeasure(SessionsHeldKpi k, SessionKpiFigures? figures, String moduleId) {
  final amount = figures?.amounts[moduleId];
  final onAttendance = moduleId == attendanceKpiId || moduleId == noShowsKpiId;
  final none = amount == null || amount.denominator == 0;
  final partial = k.reasons.contains('period_not_over') || (onAttendance && k.reasons.contains('attendance_open'));
  return BiMeasure(
    numerator: amount?.numerator ?? 0,
    denominator: amount?.denominator,
    quality: {
      for (final q in k.quality)
        if (q != KpiQuality.partial || partial) q,
      if (none) KpiQuality.notApplicable,
      if (!none && amount.numerator == 0) KpiQuality.knownZero,
    },
    reasons: k.reasons,
    detail: SessionMeasure(k, figures),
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
  final read = biSessionsHeldProvider(workspaceId, period, compared, cut);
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
  final keys = [...parts.keys, ...past.keys.where((k) => !parts.containsKey(k))];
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
      if (now.others != null || then?.others != null)
        row(SessionKpiQuery.others, null, now.others, then?.others),
    ],
    computedAt: now.computedAt,
  );
}
