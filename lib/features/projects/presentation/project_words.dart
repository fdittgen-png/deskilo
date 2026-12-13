// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words the projects screens say for the domain's values, and the one
// place they read the workspace's clock.
import '../../../core/time/workspace_time.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';

/// The name of [kind].
String projectKindName(AppLocalizations l10n, ProjectKind kind) =>
    switch (kind) {
      ProjectKind.project => l10n.projectsKindProject,
      ProjectKind.event => l10n.projectsKindEvent,
      ProjectKind.time => l10n.projectsKindTime,
      ProjectKind.sale => l10n.projectsKindSale,
      ProjectKind.purchase => l10n.projectsKindPurchase,
      ProjectKind.partner => l10n.projectsKindPartner,
    };

/// The name of [unit].
String projectUnitName(AppLocalizations l10n, ProjectDurationUnit unit) =>
    switch (unit) {
      ProjectDurationUnit.hours => l10n.projectsUnitHours,
      ProjectDurationUnit.days => l10n.billingPackageDays,
      ProjectDurationUnit.weeks => l10n.projectsUnitWeeks,
      ProjectDurationUnit.months => l10n.projectsUnitMonths,
    };

/// The sentence under a field with [problem].
String projectProblemText(AppLocalizations l10n, ProjectFieldProblem problem) =>
    switch (problem) {
      ProjectFieldProblem.required => l10n.projectsRequired,
      ProjectFieldProblem.wholeNumber => l10n.projectsWholeNumber,
      ProjectFieldProblem.amount => l10n.projectsAmount,
    };

/// The workspace's wall-clock time (`HH:mm`) an entry shows on the calendar
/// at; empty for an entry with no time.
String projectEntryClock(ProjectEntry entry) => switch (entry.atTime) {
  final at? => projectWall(at).toString().substring(11, 16),
  null => '',
};

/// A project's customer, its period and the words for what is missing.
({String customer, String ends}) projectLineParts(
  AppLocalizations l10n,
  Project project,
  Map<String, String> customers,
) => (
  customer: customers[project.customer] ?? l10n.projectsNoValue,
  ends: project.ends ?? l10n.projectsOpenEnd,
);

/// [instant] on the workspace's wall clock.
DateTime projectWall(DateTime instant) => WorkspaceTime.wall(instant);

/// The workspace's calendar day at [now].
DateTime projectToday(DateTime now) => WorkspaceTime.dateOf(now);

/// [hour]:[minute] on [day] on the workspace's clock.
DateTime projectAt(DateTime day, int hour, int minute) =>
    WorkspaceTime.at(day.year, day.month, day.day, hour, minute);
