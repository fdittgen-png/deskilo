// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of the projects editor and of a project's figures, without
// widgets: what a typed value must be, which day an editor opens on and
// what a project adds up to.
import 'dart:math' as math;

import '../../../core/format/decimal_input.dart';
import 'project.dart';
import 'project_dates.dart';

/// What is wrong with one typed value.
enum ProjectFieldProblem { required, wholeNumber, amount }

/// The number typed in [raw] as point-decimal text (`1,5` is `1.5`), or
/// [raw] trimmed when it is no number.
String projectNumberText(String raw) =>
    decimalTextFromInput(raw, grouping: false) ?? raw.trim();

final _amount = RegExp(r'^\d+([.]\d{1,2})?$');

/// The problem of [raw] in a field that must be filled unless [optional],
/// and must then be a positive whole number ([whole]) or a positive amount
/// with up to two decimals ([money]); null when it is fine.
ProjectFieldProblem? projectFieldProblem(
  String raw, {
  bool optional = false,
  bool whole = false,
  bool money = false,
}) {
  final v = projectNumberText(raw);
  if (v.isEmpty) return optional ? null : ProjectFieldProblem.required;
  if (whole && (int.tryParse(v) ?? 0) <= 0) {
    return ProjectFieldProblem.wholeNumber;
  }
  if (money && (!_amount.hasMatch(v) || num.parse(v) <= 0)) {
    return ProjectFieldProblem.amount;
  }
  return null;
}

/// The day an editor of [kind] opens on: the chosen [day], or the start of
/// the open [project] when that day lies before it — and always for a
/// partner, who joins the whole project.
DateTime projectEditorDay(ProjectKind kind, DateTime day, Project? project) {
  if (project == null) return day;
  final before = projectDay(day).compareTo(project.starts) < 0;
  return kind == ProjectKind.partner || before
      ? DateTime.parse(project.starts)
      : day;
}

/// The entries of a project its invoice holds: the open time and sales, no document made from them yet.
List<ProjectEntry> projectInvoiceable(List<ProjectEntry> entries) => [
  for (final e in entries)
    if (e.open && (e.kind == ProjectKind.time || e.kind == ProjectKind.sale)) e,
];

/// The minutes of billable time on [entries].
int projectMinutes(List<ProjectEntry> entries) => entries
    .where((e) => e.kind == ProjectKind.time)
    .fold<int>(0, (n, e) => n + e.minutes);

/// The net sales of [entries]: time at its hourly price, the rest once.
num projectNetSales(List<ProjectEntry> entries) => entries.fold<num>(
  0,
  (n, e) =>
      n + (e.sell ?? 0) * (e.kind == ProjectKind.time ? e.minutes / 60 : 1),
);

/// [price] in the smallest unit of a currency with [digits] decimals.
int projectMinor(num price, int digits) => (price * math.pow(10, digits)).round();

/// What [entry] comes to at [price], in the smallest unit of a currency with [digits] decimals: a time's price is for an
/// hour, anything else's for the whole.
int projectEntryTotal(ProjectEntry entry, num price, int digits) {
  final unit = projectMinor(price, digits);
  return entry.kind == ProjectKind.time ? (unit * entry.minutes / 60).round() : unit;
}

/// The hourly rates already used on [entries], one per kind of work (the
/// newest entry's): offered again when time is logged.
List<ProjectEntry> projectRates(List<ProjectEntry> entries) => {
  for (final e in entries.where((e) => e.kind == ProjectKind.time)) e.label: e,
}.values.toList();

/// The roles a supplier holds as a partner on [entries].
List<String> partnerRoles(List<ProjectEntry> entries, String supplier) => [
  for (final e in entries)
    if (e.kind == ProjectKind.partner && e.supplier == supplier) e.label,
];

/// The end of a new project: [duration] [unit]s from [starts] when a
/// length in days, weeks or months was given, else the chosen [end].
DateTime? projectUntil(
  DateTime starts,
  int? duration,
  ProjectDurationUnit unit,
  DateTime? end,
) => duration != null && unit != ProjectDurationUnit.hours
    ? projectEnd(starts, duration, unit)
    : end;
