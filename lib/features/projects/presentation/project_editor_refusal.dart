// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the editor of a project shows what the server refused, and in which words: those of the form's own check where it
// has one.
import '../../../l10n/app_localizations.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import 'project_editor_names.dart';

/// The field the server's [field] is typed in; null for one the form has no field of.
String? projectFieldRefused(RefusedField? field) => _fieldOf[field];

/// The server's names of what a person types, and the field each is typed in.
const _fieldOf = {
  RefusedField.title: ProjectField.label,
  RefusedField.label: ProjectField.label,
  RefusedField.place: ProjectField.place,
  RefusedField.starts: ProjectField.start,
  RefusedField.day: ProjectField.start,
  RefusedField.ends: ProjectField.end,
  RefusedField.atTime: ProjectField.at,
  RefusedField.minutes: ProjectField.minutes,
  RefusedField.hours: ProjectField.hours,
  RefusedField.budget: ProjectField.budget,
  RefusedField.sell: ProjectField.sell,
  RefusedField.cost: ProjectField.cost,
  RefusedField.costNet: ProjectField.cost,
  RefusedField.supplier: ProjectField.supplier,
  RefusedField.category: ProjectField.category,
  RefusedField.lead: ProjectField.lead,
  RefusedField.supply: ProjectField.supply,
  RefusedField.placeCountry: ProjectField.placeCountry,
  RefusedField.vatRate: ProjectField.vatRate,
  RefusedField.costBudget: ProjectField.costBudget,
  RefusedField.worker: ProjectField.worker,
  RefusedField.quantity: ProjectField.quantity,
  RefusedField.unit: ProjectField.saleUnit,
  RefusedField.item: ProjectField.item,
  RefusedField.variant: ProjectField.variant,
};

/// What to say of [refusal] under the field [key] of the form of a [kind], in the words the form's own check uses where it
/// has one; null for a reason it does not know. [decimals] are those of the business's currency.
String? projectRefusalText(
  AppLocalizations l10n,
  String key,
  ProjectRefusal refusal, {
  required ProjectKind kind,
  required int decimals,
}) => switch ((key, refusal.reason)) {
  (ProjectField.minutes, _) => l10n.projectsTimeUnread,
  (ProjectField.at, _) => l10n.projectsTimeInvalid,
  (ProjectField.supplier, _) => l10n.projectsChooseSupplier,
  (ProjectField.lead, _) => l10n.projectsLeadGone,
  (ProjectField.worker, 'missing') => l10n.projectsChooseMember,
  (ProjectField.worker, 'unknown') => l10n.projectsWorkerGone,
  (ProjectField.supply, 'unexpected') || (ProjectField.placeCountry, 'unexpected') => l10n.buildingPlaceNotExpected,
  (ProjectField.placeCountry, _) => l10n.buildingPlaceUnknown,
  (ProjectField.supply, _) => l10n.projectsSupplyUnknown,
  (ProjectField.vatRate, _) => l10n.projectsRateGone,
  (ProjectField.start, 'missing') => l10n.dateFieldRequired,
  (ProjectField.variant, 'missing') => l10n.standaloneInvoiceLineVariantHint,
  (ProjectField.saleUnit || ProjectField.item || ProjectField.variant, _) => l10n.masterDataUnlisted,
  (_, 'outside_project') => l10n.projectsDayOutside,
  (_, 'missing') => l10n.projectsRequired,
  (_, 'before_start') => l10n.projectsEndBeforeStart,
  (_, 'too_long') => l10n.projectsTooLong(_longest(key, kind)),
  (_, 'too_large') => l10n.projectsTooLarge,
  (ProjectField.hours, 'not_positive') => l10n.projectsHoursPositive,
  (_, 'not_positive' || 'precision') => l10n.projectsAmount(refusal.digits ?? decimals),
  _ => null,
};

/// The most characters the text field [key] of the form of a [kind] may hold: a category's name, a project's or an entry's.
int _longest(String key, ProjectKind kind) => switch (key) {
  ProjectField.category => 60,
  ProjectField.place => longestProjectPlace,
  _ => kind == ProjectKind.project ? 90 : 180,
};
