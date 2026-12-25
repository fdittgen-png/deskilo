// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a reader may take away as a file at this moment: the formats, and the cards of the page's own PDF. The server
// checks the same again.
//
// Pure Dart.
library;

import 'bi_class_scope.dart';
import 'bi_modules.dart';
import 'bi_query.dart';
import 'bi_report_snapshot.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// The files this reader may export here, in the order offered: none
/// without the right to export data; a PDF while PDF export is on, the
/// data files while data export is on. The server checks the same.
List<BiExportFormat> biExportFormats(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) => [
  if (permissions.contains(WorkspacePermission.exportData)) ...[
    if (features.contains(WorkspaceFeature.pdfExport)) BiExportFormat.pdf,
    if (features.contains(WorkspaceFeature.dataExport)) ...[
      BiExportFormat.csv,
      BiExportFormat.xlsx,
    ],
  ],
];

/// Why a reader with [features] and [permissions] gets no file of [format]: the right to export is missing, or this kind
/// of file is switched off. Null when they get it.
BiExportFailure? biFormatRefusal(
  BiExportFormat format,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  if (!permissions.contains(WorkspacePermission.exportData)) return BiExportFailure.forbidden;
  return biExportFormats(features, permissions).contains(format) ? null : BiExportFailure.off;
}

/// [cards] as [features] and [permissions] leave them: refused as well where the reader does not see the figure, or not
/// the people one teacher's figure is of.
List<BiPageCard> biCardsAllowed(
  List<BiPageCard> cards,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  final seen = {for (final m in visibleBiModules(features, permissions)) m.id};
  final people = permissions.contains(WorkspacePermission.viewPersonalData);
  return [
    for (final c in cards)
      (
        module: c.module,
        filter: c.filter,
        unapplied: c.unapplied,
        refused: c.refused || !seen.contains(c.module.id) || (c.filter?.by == biTeacherDimension && !people),
      ),
  ];
}
