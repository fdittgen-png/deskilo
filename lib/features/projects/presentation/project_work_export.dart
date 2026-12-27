// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work a person sees on a project, saved as a CSV file in the words of the page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_work_csv.dart';
import '../domain/project_work_filter.dart';
import '../domain/project_work_report.dart';
import 'project_entry_line.dart' show projectQuantityText;
import 'project_parts.dart' show ProjectShown;
import 'project_period_field.dart';
import 'project_words.dart';

/// The heading of [column].
String _columnTitle(AppLocalizations l10n, ProjectWorkColumn column) => switch (column) {
  ProjectWorkColumn.day => l10n.numberSequenceDatePart,
  ProjectWorkColumn.kind => l10n.myReservationsColumnKind,
  ProjectWorkColumn.description => l10n.moneyDescriptionLabel,
  ProjectWorkColumn.person => l10n.refFacetPerson,
  ProjectWorkColumn.milestone => l10n.projectMilestoneColumn,
  ProjectWorkColumn.minutes => l10n.projectWorkMinutes,
  ProjectWorkColumn.quantity => l10n.purchasesQuantity,
  ProjectWorkColumn.price => l10n.projectWorkPrice,
  ProjectWorkColumn.net => l10n.projectWorkNet,
  ProjectWorkColumn.state => l10n.projectMilestoneColumnState,
  ProjectWorkColumn.supplier => l10n.purchasesSupplier,
  ProjectWorkColumn.cost => l10n.projectWorkCost,
  ProjectWorkColumn.costWithVat => l10n.projectWorkCostWithVat,
};

/// The export of a project's work list, started by a person on its page.
class ProjectWorkExport {
  const ProjectWorkExport(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// Saves [report], the work of [shown] a person sees, as a file. Its head names the project, what of [choices] narrows it
  /// and what its days are; [milestones] are the names by their ids, null where the business has none.
  Future<void> save({
    required ProjectWorkReport report,
    required ProjectShown shown,
    required List<BoardFilterChoice<ProjectWorkFilter>> choices,
    required Map<String, String>? milestones,
  }) async {
    final l10n = context.l10n, format = appFormatOf(context);
    final bytes = projectWorkCsv(
      report,
      currency: format.currencyCode,
      milestones: milestones != null,
      head: [
        (l10n.projectsKindProject, shown.project.title),
        (l10n.projectsColPeriod, projectWorkPeriodText(l10n, format, report.filter.period)),
        for (final choice in choices)
          if (choice.chosen case final chosen?) (choice.label, choice.values[chosen] ?? chosen),
        (l10n.projectWorkBasis, l10n.projectWorkByDay),
      ],
      words: ProjectWorkCsvWords(
        titleOf: (column) => _columnTitle(l10n, column),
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
      ),
    );
    final name = '${safeFileSlug(shown.project.title)}-${shown.today}.csv';
    Future<void> deliver() async {
      final delivery = await deliverFile(context, ref, bytes: bytes, fileName: name);
      if (context.mounted) announceFileDelivery(context, delivery, retry: deliver);
    }

    await deliver();
  }
}
