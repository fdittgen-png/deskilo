// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the five figures of the classes held are said: their titles, how each is counted, why there is none, and the names
// of the parts they are cut into.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_classes.dart';
import '../../domain/kpi_session_sales.dart';
import '../../domain/kpi_sessions.dart';
import '../../domain/session_measure.dart';
import 'bi_module_section.dart';
import 'bi_overview_views.dart' show overviewCountCell;
import 'bi_session_sales_views.dart' show sessionSalesNoneText;

/// The words one of these figures takes from the language.
typedef _Words = String Function(AppLocalizations l10n);

/// The answer behind [m]; null for a measure of another kind.
SessionMeasure? _behind(BiMeasure m) => switch (m.detail) {
  final SessionMeasure s => s,
  _ => null,
};

/// What changes the meaning of [m], the weightiest first: that there is none and why, attendance nobody marked, a period
/// that is still running. [marks] is true for the figures made from attendance.
List<String> _meaning(BiMeasure m, AppLocalizations l10n, {required bool marks}) => [
  if (m.reasons.contains('nothing_offered'))
    l10n.biSessionsNothingHeld
  else if (marks && m.denominator == 0)
    l10n.biSessionsNothingMarked,
  if (marks && m.denominator != 0 && m.reasons.contains('attendance_open')) l10n.biSessionsAttendanceOpen,
  if (m.reasons.contains('period_not_over')) l10n.biFinancePartial,
];

/// How many classes stand behind a count: "in 5 classes".
String _inClasses(BiMeasure m, AppLocalizations l10n, String locale) => switch (_behind(m)?.figures) {
  SessionKpiFigures(:final sessions) when sessions > 0 => l10n.biSessionsInClasses(sessions),
  _ => '',
};

/// The name of the part [row] in the reader's language; null leaves the name the business gave it.
String? _partName(BiRow row, AppLocalizations l10n, String locale) =>
    sessionPartName(_behind(row.current)?.answer.cut, row.key, l10n, locale);

/// The name of the part [key] of the classes cut by [cut], where the app has the word for it: a day, an hour, the others,
/// the classes in no room or without a teacher, and an amount that is of no single one. Null for what the business named itself.
String? sessionPartName(SessionKpiDimension? cut, String key, AppLocalizations l10n, String locale) {
  if (key == SessionKpiQuery.others) return l10n.biSessionsOthers;
  if (key == sessionSalesNotAllocated) return l10n.sessionSalesNotAllocated;
  if (key == SessionKpiQuery.noRoom) {
    return cut == SessionKpiDimension.practitioner ? l10n.biSessionsNoTeacher : l10n.biSessionsNoRoom;
  }
  final number = int.tryParse(key);
  if (number == null) return null;
  return switch (cut) {
    // 1 January 2024 was a Monday
    SessionKpiDimension.weekday => DateFormat.EEEE(locale).format(DateTime(2024, 1, number)),
    SessionKpiDimension.hour => DateFormat.j(locale).format(DateTime(2024, 1, 1, number)),
    _ => null,
  };
}

/// Why the figure [moduleId] of the classes has no number in [m], as far as a reader may know it: a part too small to be
/// shown, no class held, nobody marked, nothing sold.
String sessionNoneText(AppLocalizations l10n, String moduleId, BiMeasure m) => isSessionSalesKpi(moduleId)
    ? sessionSalesNoneText(l10n, m)
    : _behind(m)?.figures == null && m.reasons.contains('group_too_small')
    ? l10n.biSessionsFewCustomers
    : m.reasons.contains('nothing_offered')
    ? l10n.biSessionsNothingHeld
    : moduleId == attendanceKpiId || moduleId == noShowsKpiId
    ? l10n.biSessionsNothingMarked
    : l10n.biPrintUnknown;

/// The lines under a cut by teacher: that small groups are not shown one by one, and that a class of two stands twice.
Widget _cutLines(BuildContext context, BiResult result) {
  final answer = _behind(result.total.current)?.answer;
  final l10n = context.l10n;
  final small = Theme.of(context).textTheme.bodySmall;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // an answer cut only for the name of its one teacher has no groups to explain
      if (answer != null && (result.groups.isNotEmpty || answer.whole == null) && answer.reasons.contains('group_too_small'))
        Text(l10n.biSessionsFewCustomers, key: const ValueKey('bi-sessions-few'), style: small),
      if (answer != null && result.groups.isNotEmpty && answer.partsOverlap)
        Text(l10n.biSessionsTwoTeachers, key: const ValueKey('bi-sessions-two'), style: small),
    ],
  );
}

/// The view of one of the five figures under [title], explained by [counted].
BiModuleView _view(
  _Words title,
  _Words counted, {
  required String Function(num? value, String locale, String? currency) value,
  required String Function(BiMeasure m, AppLocalizations l10n, String locale) basis,
  bool marks = false,
}) => BiModuleView(
  title: title,
  value: value,
  basis: basis,
  note: (m, l10n, locale) => _meaning(m, l10n, marks: marks).firstOrNull,
  counted: (m, l10n, locale) => [..._meaning(m, l10n, marks: marks).skip(1), counted(l10n)],
  details: (m, l10n, format) => const [],
  action: _cutLines,
  rowLabel: _partName,
);

/// The views of the five figures, by module.
final sessionModuleViews = <String, BiModuleView>{
  fillRateKpiId: _view(
    (l10n) => l10n.biSessionsFillRate,
    (l10n) => l10n.biSessionsFillRateCounted,
    value: biPercentCell,
    basis: (m, l10n, locale) =>
        (m.denominator ?? 0) == 0 ? '' : l10n.biSessionsPlacesTaken('${m.numerator}', '${m.denominator}'),
  ),
  attendanceKpiId: _view(
    (l10n) => l10n.biSessionsAttendance,
    (l10n) => l10n.biSessionsAttendanceCounted,
    value: biPercentCell,
    marks: true,
    basis: (m, l10n, locale) =>
        (m.denominator ?? 0) == 0 ? '' : l10n.biSessionsCame('${m.numerator}', '${m.denominator}'),
  ),
  noShowsKpiId: _view(
    (l10n) => l10n.biSessionsNoShows,
    (l10n) => l10n.biSessionsNoShowsCounted,
    value: overviewCountCell,
    marks: true,
    basis: _inClasses,
  ),
  lateCancellationsKpiId: _view(
    (l10n) => l10n.biSessionsLate,
    (l10n) => l10n.biSessionsLateCounted,
    value: overviewCountCell,
    basis: _inClasses,
  ),
  waitingLengthKpiId: _view(
    (l10n) => l10n.biSessionsWaiting,
    (l10n) => l10n.biSessionsWaitingCounted,
    value: overviewCountCell,
    basis: _inClasses,
  ),
};
