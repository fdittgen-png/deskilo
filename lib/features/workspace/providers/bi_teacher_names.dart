// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names of the teachers in the figures of the classes as the pages show them: the server's own, and invented ones
// while the app is being filmed. The app hands in the names of the practitioners' own page, so that a teacher has one
// invented name everywhere; without it a teacher is named by the id the answer carries, never truly.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../domain/bi_class_scope.dart' show BiTeacherName;
import '../domain/kpi_session_sales.dart';
import '../domain/kpi_sessions.dart';
import '../domain/session_kpi_rows.dart';

/// How a page of the business names its teachers; null while nothing is filmed, when each keeps the name the server sent.
final biTeacherNamesShownProvider = FutureProvider.autoDispose.family<BiTeacherName?, String>(
  (ref, workspaceId) async => ref.watch(recordingPrivacyProvider) ? recordingName : null,
  name: 'biTeacherNamesShownProvider',
);

/// [biTeacherNamesShownProvider] asked once, outside of a build: held until it answered.
Future<BiTeacherName?> biTeacherNameNow(Ref ref, String workspaceId) async {
  final held = ref.listen(biTeacherNamesShownProvider(workspaceId).future, (_, _) {});
  try {
    return await held.read();
  } finally {
    held.close();
  }
}

/// The answer [k] on the classes held with its teachers under [name].
SessionsHeldKpi biHeldAsShown(SessionsHeldKpi k, BiTeacherName? name) =>
    name == null || k.cut != SessionKpiDimension.practitioner
    ? k
    : SessionsHeldKpi(
        from: k.from,
        to: k.to,
        cut: k.cut,
        whole: k.whole,
        parts: [for (final p in k.parts) SessionKpiPart(key: p.key, name: name(p.key, p.name), figures: p.figures)],
        others: k.others,
        partsOverlap: k.partsOverlap,
        quality: k.quality,
        reasons: k.reasons,
        computedAt: k.computedAt,
      );

/// The answer [k] on the three amounts with its teachers under [name].
SessionSalesKpi biSalesAsShown(SessionSalesKpi k, BiTeacherName? name) =>
    name == null || k.cut != SessionKpiDimension.practitioner
    ? k
    : SessionSalesKpi(
        cut: k.cut,
        currencies: [
          for (final c in k.currencies)
            SessionSalesInCurrency(
              currency: c.currency,
              whole: c.whole,
              notUsedMinor: c.notUsedMinor,
              notAllocatedMinor: c.notAllocatedMinor,
              parts: [for (final p in c.parts) (key: p.key, name: name(p.key, p.name), amounts: p.amounts)],
            ),
        ],
        partsOverlap: k.partsOverlap,
        quality: k.quality,
        reasons: k.reasons,
        computedAt: k.computedAt,
      );

/// The [row] behind a figure with its teachers under [name]. A document names nobody; its number is the business's own
/// and stays, as on the page of the invoices.
SessionFigureRow biRowAsShown(SessionFigureRow row, BiTeacherName? name) => switch (row) {
  final SessionHeldRow r when name != null => r.withTeachers([
    for (final t in r.teachers) (id: t.id, name: name(t.id, t.name)),
  ]),
  _ => row,
};
