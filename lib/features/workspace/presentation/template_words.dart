// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a template is called and described to the reader, in one place for every page that shows one.
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_template.dart';
import 'business_kind_names.dart';

/// The language of [l10n] as the words of a template name it.
String _language(AppLocalizations l10n) => l10n.localeName.split(RegExp('[_-]')).first;

/// The name of [template]: a plan this app has words for in the reader's language; a ready-made one in the words it brings;
/// any other as its author wrote it.
String templateName(AppLocalizations l10n, WorkspaceTemplate template) => switch (template.builtin) {
  BuiltinTemplate.tiny => l10n.templateTinyName,
  BuiltinTemplate.associationFr => l10n.templateAssociationFrName,
  BuiltinTemplate.unknown || null => template.nameWords[_language(l10n)] ?? template.name,
};

/// What [template] is for, in the same way as [templateName].
String templateDescription(AppLocalizations l10n, WorkspaceTemplate template) => switch (template.builtin) {
  BuiltinTemplate.tiny => l10n.templateTinyDescription,
  BuiltinTemplate.associationFr => l10n.templateAssociationFrDescription,
  BuiltinTemplate.unknown || null => template.descriptionWords[_language(l10n)] ?? template.description,
};

/// The name and the description as the search reads them.
({String name, String description}) templateWords(AppLocalizations l10n, WorkspaceTemplate template) =>
    (name: templateName(l10n, template), description: templateDescription(l10n, template));

/// What [template] holds in numbers: "2 floors, 4 desks, 8 seats", without a floor plan "3 classes, 2 passes"; in words
/// when there is neither.
String templateCounts(AppLocalizations l10n, WorkspaceTemplate template) {
  final (:levels, :desks, :seats) = template.counts;
  if (levels > 0) return l10n.libraryCounts(levels, desks, seats);
  final holds = template.contents;
  return holds.isEmpty ? l10n.libraryNoFloorPlan : contentsWords(l10n, holds);
}

/// What [tag] is called: a tag that is the code of a kind of business has the name of that kind, any other is what its
/// author wrote.
String templateTagName(AppLocalizations l10n, String tag) => businessKindLabel(l10n, tag) ?? tag;

/// [holds] in numbers, "3 classes, 2 passes"; empty for nothing.
String contentsWords(AppLocalizations l10n, TemplateContents holds) => [
  if (holds.classes > 0) l10n.templateHoldsClasses(holds.classes),
  if (holds.courses > 0) l10n.templateHoldsCourses(holds.courses),
  if (holds.appointments > 0) l10n.templateHoldsAppointments(holds.appointments),
  if (holds.services > 0) l10n.templateHoldsServices(holds.services),
  if (holds.articles > 0) l10n.templateHoldsArticles(holds.articles),
  if (holds.passes > 0) l10n.templateHoldsPasses(holds.passes),
].join(', ');
