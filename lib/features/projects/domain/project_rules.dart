// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of the projects editor and of a project's figures, without
// widgets: what a typed value must be, which day an editor opens on and
// what a project adds up to.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import '../../../core/format/decimal_input.dart';
import 'project.dart';
import 'project_amount.dart';
import 'project_dates.dart' show projectDay;

/// What is wrong with one typed value.
enum ProjectFieldProblem { required, wholeNumber, amount, hours }

/// The number typed in [raw] as point-decimal text (`1,5` is `1.5`), or
/// [raw] trimmed when it is no number.
String projectNumberText(String raw) =>
    decimalTextFromInput(raw, grouping: false) ?? raw.trim();

/// [value] as a field holds it: a whole number without decimals.
String projectNumberInput(num value) => value == value.roundToDouble() ? '${value.round()}' : '$value';

final _amount = RegExp(r'^\d+(?:[.](\d+))?$');

/// Whether [text] is a positive amount with at most [decimals] decimals.
bool _amountFits(String text, int decimals) {
  final read = _amount.firstMatch(text);
  return read != null && (read[1]?.length ?? 0) <= decimals && text.contains(RegExp('[1-9]'));
}

/// The problem of [raw] in a field that must be filled unless [optional],
/// and must then be a positive whole number ([whole]) or a positive amount
/// with at most [decimals] decimals; null when it is fine.
ProjectFieldProblem? projectFieldProblem(
  String raw, {
  bool optional = false,
  bool whole = false,
  int? decimals,
}) {
  final v = projectNumberText(raw);
  if (v.isEmpty) return optional ? null : ProjectFieldProblem.required;
  if (whole && (int.tryParse(v) ?? 0) <= 0) {
    return ProjectFieldProblem.wholeNumber;
  }
  if (decimals != null && !_amountFits(v, decimals)) {
    return ProjectFieldProblem.amount;
  }
  return null;
}

/// The problem of [raw] as a project's planned hours, which may be left empty and have at most [decimals] decimals; null
/// when they are fine.
ProjectFieldProblem? plannedHoursProblem(String raw, {required int decimals}) =>
    switch (num.tryParse(projectNumberText(raw))) {
      final hours? when hours <= 0 => ProjectFieldProblem.hours,
      _ => projectFieldProblem(raw, optional: true, decimals: decimals),
    };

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

/// The net sales of [entries]: the sum of what each of them shows, so the total is the sum of its lines. An entry of a
/// kind this app does not know counts for nothing.
ExactDecimal projectNetSales(List<ProjectEntry> entries, int digits) => projectAmountSum([
  for (final e in entries.where((e) => e.kind != ProjectKind.unknown))
    if (e.sell case final price?) projectEntryTotal(e, price, digits),
]);

/// What [entry] comes to at [price] in a currency with [digits] decimals: a time's price is for an hour, anything else's
/// for the whole. A price from before with more decimals than the currency has keeps them.
ExactDecimal projectEntryTotal(ProjectEntry entry, ExactDecimal price, int digits) =>
    entry.kind == ProjectKind.time ? projectTimeAmount(price, entry.minutes, digits) : price;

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
