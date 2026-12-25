// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a template is called and described to the reader, in one place for every page that shows one.
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_template.dart';

/// The name of [template]: a built-in plan's in the reader's language, by its key; any other's as its author wrote it. A
/// built-in key this version does not know keeps the stored name.
String templateName(AppLocalizations l10n, WorkspaceTemplate template) => switch (template.builtin) {
  BuiltinTemplate.tiny => l10n.templateTinyName,
  BuiltinTemplate.associationFr => l10n.templateAssociationFrName,
  BuiltinTemplate.unknown || null => template.name,
};

/// What [template] is for, in the same way as [templateName].
String templateDescription(AppLocalizations l10n, WorkspaceTemplate template) => switch (template.builtin) {
  BuiltinTemplate.tiny => l10n.templateTinyDescription,
  BuiltinTemplate.associationFr => l10n.templateAssociationFrDescription,
  BuiltinTemplate.unknown || null => template.description,
};

/// The name and the description as the search reads them.
({String name, String description}) templateWords(AppLocalizations l10n, WorkspaceTemplate template) =>
    (name: templateName(l10n, template), description: templateDescription(l10n, template));

/// What [template] holds in numbers: "2 floors, 4 desks, 8 seats"; in words when it holds no floor plan.
String templateCounts(AppLocalizations l10n, WorkspaceTemplate template) {
  if (template.floorPlan.isEmpty) return l10n.libraryNoFloorPlan;
  final (:levels, :desks, :seats) = template.counts;
  return l10n.libraryCounts(levels, desks, seats);
}
