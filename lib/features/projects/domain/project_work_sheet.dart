// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work a person sees on a project as a sheet to print, in words: whose it is, what the list was narrowed by, the rows in
// the order shown and what they come to. How it is drawn is said in project_work_pdf.dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project.dart';
import 'project_work_columns.dart';
import 'project_work_report.dart';

/// How the sheet writes a day, minutes, an amount in the smallest unit of the currency, and a price as it was typed.
typedef ProjectWorkFormats = ({
  String Function(String day) day,
  String Function(int minutes) time,
  String Function(int minor) money,
  String Function(ExactDecimal price) price,
});

/// The rows of the work as a table of words.
class ProjectWorkTable {
  const ProjectWorkTable({required this.columns, required this.headings, required this.rows});

  /// The rows of [report] with the columns the person may read, those of the [milestones] only while the business has them.
  factory ProjectWorkTable.of(
    ProjectWorkReport report, {
    required bool milestones,
    required ProjectWorkWords words,
    required ProjectWorkFormats formats,
  }) {
    final columns = projectWorkColumns(milestones: milestones, seesCost: report.seesCost, pricesWithVat: report.pricesWithVat);
    return ProjectWorkTable(
      columns: columns,
      headings: [for (final column in columns) words.titleOf(column)],
      rows: [
        for (final e in report.rows) [for (final column in columns) _cell(e, column, report.digits, words, formats)],
      ],
    );
  }

  final List<ProjectWorkColumn> columns;

  /// The headings of the [columns], and the cells of each row under them.
  final List<String> headings;
  final List<List<String>> rows;

  /// The cell of [e] under [column]; empty where there is nothing to say.
  static String _cell(
    ProjectEntry e,
    ProjectWorkColumn column,
    int digits,
    ProjectWorkWords words,
    ProjectWorkFormats formats,
  ) {
    /// [minor] as an amount; empty for none.
    String amount(int? minor) => minor == null ? '' : formats.money(minor);
    /// The price as it was typed, under the heading that says whether the VAT is in it.
    String price({required bool gross}) => switch (e.sell) {
      final typed? when e.sellGross == gross => formats.price(typed),
      _ => '',
    };
    return switch (column) {
      ProjectWorkColumn.day => formats.day(e.day),
      ProjectWorkColumn.kind => words.kindOf(e),
      ProjectWorkColumn.description => e.label,
      ProjectWorkColumn.person => words.personOf(e),
      ProjectWorkColumn.milestone => words.milestoneOf(e),
      ProjectWorkColumn.minutes => e.timed ? formats.time(e.minutes) : '',
      ProjectWorkColumn.quantity => words.quantityOf(e),
      ProjectWorkColumn.price => price(gross: false),
      ProjectWorkColumn.priceWithVat => price(gross: true),
      ProjectWorkColumn.net => amount(projectEntryNet(e, digits)),
      ProjectWorkColumn.state => words.stateOf(e),
      ProjectWorkColumn.supplier => words.supplierOf(e),
      ProjectWorkColumn.cost => amount(projectEntryCost(e, e.costNet, digits)),
      ProjectWorkColumn.costWithVat => amount(e.costNet == null ? projectEntryCost(e, e.cost, digits) : null),
    };
  }
}

/// Everything the sheet says, ready to be drawn.
class ProjectWorkSheet {
  const ProjectWorkSheet({
    required this.business,
    required this.title,
    required this.head,
    required this.table,
    required this.totals,
    required this.notes,
  });

  /// The name of the business and what the sheet is.
  final String business, title;

  /// What the list was narrowed by and what its days are, a name and a value each.
  final List<(String, String)> head;
  final ProjectWorkTable table;

  /// What the rows come to, a name and a figure each.
  final List<(String, String)> totals;

  /// What the totals leave out, a sentence each.
  final List<String> notes;
}
