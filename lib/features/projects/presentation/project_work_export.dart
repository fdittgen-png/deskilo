// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work a person sees on a project on its way out of the page, in the words of the page: saved as a CSV file, or as a PDF
// to print. Both have the rows shown and the columns the person may read.
import 'dart:typed_data';

import 'package:deskilo_document_model/deskilo_document_model.dart' show Paper;
import 'package:deskilo_document_pdf/paper_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw show Font;

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/invoice_documents.dart' show developmentMark;
import '../../money/presentation/report_layout_actions.dart' show businessPaperOf;
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_work_columns.dart';
import '../domain/project_work_csv.dart';
import '../domain/project_work_filter.dart';
import '../domain/project_work_pdf.dart';
import '../domain/project_work_report.dart';
import '../domain/project_work_sheet.dart';
import 'project_entry_line.dart' show projectQuantityText;
import 'project_parts.dart' show ProjectShown;
import 'project_period_field.dart';
import 'project_time_words.dart' show projectTimeText;
import 'project_words.dart';
import 'project_work_totals.dart';

/// The heading of [column] in the file.
String _columnTitle(AppLocalizations l10n, ProjectWorkColumn column) => switch (column) {
  ProjectWorkColumn.day => l10n.numberSequenceDatePart,
  ProjectWorkColumn.kind => l10n.myReservationsColumnKind,
  ProjectWorkColumn.description => l10n.moneyDescriptionLabel,
  ProjectWorkColumn.person => l10n.refFacetPerson,
  ProjectWorkColumn.milestone => l10n.projectMilestoneColumn,
  ProjectWorkColumn.minutes => l10n.projectWorkMinutes,
  ProjectWorkColumn.quantity => l10n.purchasesQuantity,
  ProjectWorkColumn.price => l10n.projectWorkPrice,
  ProjectWorkColumn.priceWithVat => l10n.projectsFieldSellGross,
  ProjectWorkColumn.net => l10n.projectWorkNet,
  ProjectWorkColumn.state => l10n.projectMilestoneColumnState,
  ProjectWorkColumn.supplier => l10n.purchasesSupplier,
  ProjectWorkColumn.cost => l10n.projectWorkCost,
  ProjectWorkColumn.costWithVat => l10n.projectWorkCostWithVat,
};

/// The way of a project's work list out of its page, started by a person there.
class ProjectWorkExport {
  const ProjectWorkExport(
    this.context,
    this.ref, {
    required this.report,
    required this.shown,
    required this.choices,
    required this.milestones,
  });

  final BuildContext context;
  final WidgetRef ref;

  /// The work of [shown] a person sees, with its totals.
  final ProjectWorkReport report;
  final ProjectShown shown;

  /// The filters beside the period; those that are set stand in the head.
  final List<BoardFilterChoice<ProjectWorkFilter>> choices;

  /// The names of the milestones by their ids; null where the business has none.
  final Map<String, String>? milestones;

  /// Saves the rows as a CSV file.
  Future<void> save() => _deliver(
    projectWorkCsv(
      report,
      currency: appFormatOf(context).currencyCode,
      milestones: milestones != null,
      head: [(context.l10n.projectsKindProject, shown.project.title), ..._head()],
      words: _words((column) => _columnTitle(context.l10n, column)),
    ),
    'csv',
  );

  /// Makes the PDF of the rows with their totals, on the paper of the business. One that could not be made is said.
  Future<void> print() => runGuarded(
    context,
    domain: 'projects',
    message: 'print of the work list failed',
    errorText: context.l10n.projectWorkPrintFailed,
    action: () async {
      final sheet = _sheet(), pageLabel = context.l10n.invoicePdfPage, mark = developmentMark(context, ref);
      final paper = pdfPageFormatOf(businessPaperOf(ref) ?? Paper.a4);
      final bytes = await projectWorkPdf(
        sheet,
        paper: paper,
        fonts: (
          base: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')),
          bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf')),
        ),
        pageLabel: pageLabel,
        mark: mark,
      );
      if (context.mounted) await _deliver(bytes, 'pdf');
    },
  );

  /// What the printed sheet says.
  ProjectWorkSheet _sheet() {
    final l10n = context.l10n, format = appFormatOf(context);
    return ProjectWorkSheet(
      business: ref.read(currentWorkspaceProvider).value?.name ?? '',
      title: '${shown.project.title} · ${l10n.projectsTabWork}',
      head: _head(),
      table: ProjectWorkTable.of(
        report,
        milestones: milestones != null,
        // a sheet is read by people: hours, where the file has minutes to calculate with
        words: _words(
          (column) => column == ProjectWorkColumn.minutes ? l10n.dataReportColumnHours : _columnTitle(l10n, column),
        ),
        formats: (
          day: format.isoDay,
          time: (minutes) => projectTimeText(l10n, format, minutes),
          money: format.money,
          price: (price) => projectMoney(format, price),
        ),
      ),
      totals: projectWorkFigures(l10n, format, report.totals),
      notes: [
        ...projectWorkLeftOut(l10n, format, report.totals),
        if (!report.seesCost) l10n.projectWorkNoSuppliers,
      ],
    );
  }

  /// What narrows the list and what its days are, a name and a value each.
  List<(String, String)> _head() {
    final l10n = context.l10n;
    return [
      (l10n.projectsColPeriod, projectWorkPeriodText(l10n, appFormatOf(context), report.filter.period)),
      for (final choice in choices)
        if (choice.chosen case final chosen?) (choice.label, choice.values[chosen] ?? chosen),
      (l10n.projectWorkBasis, l10n.projectWorkByDay),
    ];
  }

  /// The words of the rows under the headings of [titleOf].
  ProjectWorkWords _words(String Function(ProjectWorkColumn column) titleOf) {
    final l10n = context.l10n, format = appFormatOf(context);
    return ProjectWorkWords(
      titleOf: titleOf,
      kindOf: (e) => projectKindName(l10n, e.kind, given: e.kindName),
      personOf: (e) => shown.people.nameOf(e.worker) ?? '',
      supplierOf: (e) => shown.supplierOf(e) ?? '',
      milestoneOf: (e) => milestones?[e.milestone] ?? '',
      quantityOf: (e) => switch (e.quantity) {
        final quantity? => projectQuantityText(l10n, format, quantity, e.unit),
        null => '',
      },
      stateOf: (ProjectEntry e) => switch (e.state) {
        final state? => projectEntryStateText(l10n, state),
        null => '',
      },
    );
  }

  /// Hands over [bytes] under the name of the project and the day, with the [ending] of its kind, and says how that went.
  Future<void> _deliver(Uint8List bytes, String ending) async {
    final delivery = await deliverFile(
      context,
      ref,
      bytes: bytes,
      fileName: '${safeFileSlug(shown.project.title)}-${shown.today}.$ending',
    );
    if (context.mounted) announceFileDelivery(context, delivery, retry: () => _deliver(bytes, ending));
  }
}
