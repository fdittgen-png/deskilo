// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of the projects editor and of a project's page, without
// widgets: what a typed value must be, which day an editor opens on, what
// an entry comes to and which entries a part of the page shows.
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

/// The entries of a project its invoice may hold: the time and the sales that are ready.
List<ProjectEntry> projectInvoiceable(List<ProjectEntry> entries) => [
  for (final e in entries)
    if (e.invoiceable) e,
];

/// How many entries of a project's timeline are still to come, and how many are up to today.
const _timelineAhead = 3, _timelineBehind = 5;

/// The timeline of the project with [entries] on the day [today], the newest first: the next few entries still to come,
/// and the last few up to today. Who works on the project is no entry of it.
({List<ProjectEntry> ahead, List<ProjectEntry> behind}) projectTimeline(List<ProjectEntry> entries, String today) {
  int byTime(ProjectEntry a, ProjectEntry b) => switch (a.day.compareTo(b.day)) {
    0 => (a.atTime?.millisecondsSinceEpoch ?? 0).compareTo(b.atTime?.millisecondsSinceEpoch ?? 0),
    final days => days,
  };
  final work = projectWork(entries)..sort(byTime);
  return (
    ahead: work.where((e) => e.day.compareTo(today) > 0).take(_timelineAhead).toList().reversed.toList(),
    behind: work.reversed.where((e) => e.day.compareTo(today) <= 0).take(_timelineBehind).toList(),
  );
}

/// What is done on a project: its [entries] without the people who do it.
List<ProjectEntry> projectWork(List<ProjectEntry> entries) => [
  for (final e in entries)
    if (e.kind != ProjectKind.partner) e,
];

/// What [entry] comes to at [price], what it sells for or what it costs, in a currency with [digits] decimals: a time's
/// price is for an hour, that of a sale with a quantity for one unit, anything else's for the whole. A price from before
/// with more decimals than the currency has keeps them.
ExactDecimal projectEntryTotal(ProjectEntry entry, ExactDecimal price, int digits) =>
    switch ((entry.kind, entry.quantity)) {
      (ProjectKind.time, _) => projectTimeAmount(price, entry.minutes, digits),
      (_, final quantity?) => projectQuantityAmount(price, quantity, digits),
      _ => price,
    };

/// What [entry] comes to at [price] in the smallest unit of a currency with [digits] decimals, as the server adds it up.
int projectEntryMinor(ProjectEntry entry, ExactDecimal price, int digits) => switch ((entry.kind, entry.quantity)) {
  (ProjectKind.time, _) => projectTimeMinor(price, entry.minutes, digits),
  (_, final quantity?) => projectMinorOf(price, digits, count: quantity.units, parts: quantity.denominator),
  _ => projectMinorOf(price, digits, count: BigInt.one, parts: BigInt.one),
};

/// What [entry] sells for before VAT, in a currency with [digits] decimals: a price with the VAT in it comes to what the
/// server says its invoice line does. Null without a price, and where the server did not say it.
ExactDecimal? projectEntrySales(ProjectEntry entry, int digits) => switch ((entry.sell, entry.sellNet)) {
  (null, _) => null,
  (final price?, _) when !entry.sellGross => projectEntryTotal(entry, price, digits),
  (_, final net?) => projectAmountOfMinor(net, digits),
  _ => null,
};

/// The hourly rates already used on [entries], one per kind of work (the
/// newest entry's that has a price): offered again when time is logged.
List<ProjectEntry> projectRates(List<ProjectEntry> entries) => {
  for (final e in entries.where((e) => e.kind == ProjectKind.time && !e.unpriced)) e.label: e,
}.values.toList();

/// The roles a supplier holds as a partner on [entries].
List<String> partnerRoles(List<ProjectEntry> entries, String supplier) => [
  for (final e in entries)
    if (e.kind == ProjectKind.partner && e.supplier == supplier) e.label,
];
