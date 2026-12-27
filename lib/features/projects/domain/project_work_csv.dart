// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work a person sees on a project as a CSV file: what it was narrowed by, then the rows in the order shown. Every text
// goes through the one cell writer, so a description that begins like a formula stays text; a time is in whole minutes and an
// amount a plain number in the currency's own decimals. A column the person may not read is not there at all.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal;

import '../../../core/text/csv.dart';
import 'project.dart';
import 'project_amount.dart';
import 'project_work_report.dart';

/// The columns of the report, in their order.
enum ProjectWorkColumn { day, kind, description, person, milestone, minutes, quantity, price, net, state, supplier, cost, costWithVat }

/// The columns a person reads: those of the [milestones] while the business has them, those of the costs when [seesCost].
List<ProjectWorkColumn> projectWorkColumns({required bool milestones, required bool seesCost}) => [
  for (final column in ProjectWorkColumn.values)
    if (switch (column) {
      ProjectWorkColumn.milestone => milestones,
      ProjectWorkColumn.supplier || ProjectWorkColumn.cost || ProjectWorkColumn.costWithVat => seesCost,
      _ => true,
    })
      column,
];

/// The words of the file in the reader's language; an entry without the thing asked for answers an empty text.
class ProjectWorkCsvWords {
  const ProjectWorkCsvWords({
    required this.titleOf,
    required this.kindOf,
    required this.personOf,
    required this.supplierOf,
    required this.milestoneOf,
    required this.quantityOf,
    required this.stateOf,
  });

  /// The heading of a column.
  final String Function(ProjectWorkColumn column) titleOf;
  final String Function(ProjectEntry entry) kindOf, personOf, supplierOf, milestoneOf, quantityOf, stateOf;
}

/// [report] as a CSV file in [currency]: the lines of [head] with a name and a value each, an empty line, the headings and
/// the rows. UTF-8 with CRLF.
Uint8List projectWorkCsv(
  ProjectWorkReport report, {
  required String currency,
  required bool milestones,
  required List<(String, String)> head,
  required ProjectWorkCsvWords words,
}) {
  final columns = projectWorkColumns(milestones: milestones, seesCost: report.seesCost);
  final lines = [
    for (final (name, value) in head) '${csvCell(name)},${csvCell(value)}',
    '',
    columns.map((c) => csvCell(words.titleOf(c))).join(','),
    for (final e in report.rows) columns.map((c) => _cell(e, c, report.digits, currency, words)).join(','),
  ];
  return Uint8List.fromList(utf8.encode('${lines.join('\r\n')}\r\n'));
}

/// The cell of [e] under [column].
String _cell(ProjectEntry e, ProjectWorkColumn column, int digits, String currency, ProjectWorkCsvWords words) {
  /// [minor] as the file writes an amount; empty for none.
  String amount(int? minor) => minor == null ? '' : csvAmount(minor, currency);
  return switch (column) {
    ProjectWorkColumn.day => e.day,
    ProjectWorkColumn.kind => csvCell(words.kindOf(e)),
    ProjectWorkColumn.description => csvCell(e.label),
    ProjectWorkColumn.person => csvCell(words.personOf(e)),
    ProjectWorkColumn.milestone => csvCell(words.milestoneOf(e)),
    ProjectWorkColumn.minutes => e.timed ? '${e.minutes}' : '',
    ProjectWorkColumn.quantity => csvCell(words.quantityOf(e)),
    ProjectWorkColumn.price => e.sell == null ? '' : _price(e.sell!, currency),
    ProjectWorkColumn.net => amount(projectEntryNet(e, digits)),
    ProjectWorkColumn.state => csvCell(words.stateOf(e)),
    ProjectWorkColumn.supplier => csvCell(words.supplierOf(e)),
    ProjectWorkColumn.cost => amount(projectEntryCost(e, e.costNet, digits)),
    // a cost from before holds its VAT: beside the others it would be read as one before VAT
    ProjectWorkColumn.costWithVat => amount(e.costNet == null ? projectEntryCost(e, e.cost, digits) : null),
  };
}

/// The price [amount] of one hour or one piece: as the currency writes it, and whole when it has more decimals than that.
String _price(ExactDecimal amount, String currency) {
  final digits = Currencies.minorDigits(currency);
  return projectAmountDecimals(amount) > digits
      ? projectAmountText(amount)
      : csvAmount(projectAmountUnits(amount, digits).toInt(), currency);
}
