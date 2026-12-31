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
import 'project_work_columns.dart';
import 'project_work_report.dart';

/// [report] as a CSV file in [currency]: the lines of [head] with a name and a value each, an empty line, the headings and
/// the rows. UTF-8 with CRLF.
Uint8List projectWorkCsv(
  ProjectWorkReport report, {
  required String currency,
  required bool milestones,
  required List<(String, String)> head,
  required ProjectWorkWords words,
}) {
  final columns = projectWorkColumns(milestones: milestones, seesCost: report.seesCost, pricesWithVat: report.pricesWithVat);
  final lines = [
    for (final (name, value) in head) '${csvCell(name)},${csvCell(value)}',
    '',
    columns.map((c) => csvCell(words.titleOf(c))).join(','),
    for (final e in report.rows) columns.map((c) => _cell(e, c, report.digits, currency, words)).join(','),
  ];
  return Uint8List.fromList(utf8.encode('${lines.join('\r\n')}\r\n'));
}

/// The cell of [e] under [column].
String _cell(ProjectEntry e, ProjectWorkColumn column, int digits, String currency, ProjectWorkWords words) {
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
    // a price with the VAT in it beside the others would be read as one before VAT
    ProjectWorkColumn.price => e.sell == null || e.sellGross ? '' : _price(e.sell!, currency),
    ProjectWorkColumn.priceWithVat => e.sell == null || !e.sellGross ? '' : _price(e.sell!, currency),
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
