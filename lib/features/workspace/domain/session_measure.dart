// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One of the five figures of the classes held, read out of the answer of the server that holds all five. The cards of the
// analysis and every exported copy read it here, so they cannot differ. Pure Dart.
library;

import 'bi_result.dart';
import 'kpi_classes.dart';
import 'kpi_contract.dart';
import 'kpi_sessions.dart';

/// What stands behind a measure on classes: the whole answer, and the figures of the group of the row.
class SessionMeasure {
  const SessionMeasure(this.answer, this.figures);

  final SessionsHeldKpi answer;

  /// Null for a group the answer does not have.
  final SessionKpiFigures? figures;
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
