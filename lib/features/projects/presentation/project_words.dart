// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words the projects screens say for the domain's values, and the one
// place they read the workspace's clock.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal;

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_draft.dart' show ProjectPart;
import '../domain/project_rules.dart';
import 'project_contacts.dart';
import 'project_time_words.dart';

/// The name of [kind]; [given] is what the server calls a kind this app does not know.
String projectKindName(AppLocalizations l10n, ProjectKind kind, {String given = ''}) =>
    switch (kind) {
      ProjectKind.project => l10n.projectsKindProject,
      ProjectKind.event => l10n.projectsKindEvent,
      ProjectKind.time => l10n.projectsKindTime,
      ProjectKind.sale => l10n.projectsKindSale,
      ProjectKind.purchase => l10n.projectsKindPurchase,
      ProjectKind.partner => l10n.refFacetPerson,
      ProjectKind.unknown => given,
    };

/// The name of [unit].
String projectUnitName(AppLocalizations l10n, ProjectDurationUnit unit) =>
    switch (unit) {
      ProjectDurationUnit.days => l10n.billingPackageDays,
      ProjectDurationUnit.weeks => l10n.projectsUnitWeeks,
      ProjectDurationUnit.months => l10n.projectsUnitMonths,
    };

/// The name of the field a project's [part] is changed in.
String projectPartName(AppLocalizations l10n, ProjectPart part) => switch (part) {
  ProjectPart.title => l10n.projectsFieldName,
  ProjectPart.customer => l10n.invoicingColCustomer,
  ProjectPart.starts => l10n.projectsFieldStart,
  ProjectPart.ends => l10n.projectsFieldEnd,
  ProjectPart.hours => l10n.projectsFieldHours,
  ProjectPart.budget => l10n.projectsFieldBudget,
  ProjectPart.category => l10n.servicesCategory,
  ProjectPart.lead => l10n.projectsFieldLead,
  ProjectPart.costBudget => l10n.projectsFieldCostBudget,
  ProjectPart.supply => l10n.projectsFieldSupply,
  ProjectPart.vatRate => l10n.standaloneInvoiceLineRate,
};

/// The sentence under a field with [problem]; its amount may have [decimals].
String projectProblemText(AppLocalizations l10n, ProjectFieldProblem problem, {int decimals = 2}) =>
    switch (problem) {
      ProjectFieldProblem.required => l10n.projectsRequired,
      ProjectFieldProblem.wholeNumber => l10n.projectsWholeNumber,
      ProjectFieldProblem.amount => l10n.projectsAmount(decimals),
      ProjectFieldProblem.hours => l10n.projectsHoursPositive,
    };

/// What to say of a write that failed with [error]: that it is not known to be saved when no answer came, else that it
/// was refused.
String projectFailureText(AppLocalizations l10n, Object error) => writeMayBeSaved(error)
    ? l10n.projectsNoAnswer
    : guardedFailureText(l10n, error, otherwise: l10n.projectsChangeRefused);

/// [amount] with the currency of [format]. One from before with more decimals than the currency has shows them all, with
/// the currency's code.
String projectMoney(AppFormat format, ExactDecimal amount) {
  final digits = Currencies.minorDigits(format.currencyCode);
  return projectAmountDecimals(amount) > digits
      ? format.exactMajor(projectAmountText(amount), format.currencyCode)
      : format.money(projectAmountUnits(amount, digits).toInt());
}

/// The workspace's wall-clock time (`HH:mm`) an entry shows on the calendar
/// at; empty for an entry with no time.
String projectEntryClock(WorkspaceCalendar? calendar, ProjectEntry entry) => switch (entry.atTime) {
  final at? => projectWall(calendar, at).toString().substring(11, 16),
  null => '',
};

/// The name of the customer of [project], from [customers]: that it has none is said, and a name that could not be read
/// is left out.
String projectCustomerText(AppLocalizations l10n, Project project, Map<String, String> customers) =>
    project.customer == null ? l10n.projectsNoCustomer : customers[project.customer] ?? '';

/// When [project] runs, its days as [format] writes them: "13 Dec 2026 – 20 Jan 2027", "13 Dec 2026, open end".
String projectPeriodText(AppLocalizations l10n, AppFormat format, Project project) => switch (project.ends) {
  final ends? => l10n.projectsPeriod(format.isoDay(project.starts), format.isoDay(ends)),
  null => l10n.projectsOpenEnd(format.isoDay(project.starts)),
};

/// One line about [project]: its customer, its category when it has one, and its period.
String projectSummary(AppLocalizations l10n, AppFormat format, Project project, ProjectContacts contacts) => [
  projectCustomerText(l10n, project, contacts.customers),
  project.category,
  projectPeriodText(l10n, format, project),
].where((part) => part.isNotEmpty).join(' · ');

/// The time recorded on [project], [minutes], out of the hours planned for it: "Time: 5 h 30 min of 20 h".
String projectTimeFigure(AppLocalizations l10n, AppFormat format, Project project, int minutes) {
  final time = projectTimeText(l10n, format, minutes);
  return switch (project.hours) {
    final hours? => l10n.projectsTimeOf(time, projectTimeText(l10n, format, (hours * 60).round())),
    null => l10n.projectsTimeNoPlan(time),
  };
}

/// What the time and the sales on [project] come to, [sales], out of its budget: "€1,478.33 of €12,000.00".
String projectSalesFigure(AppLocalizations l10n, AppFormat format, Project project, ExactDecimal sales) {
  final shown = projectMoney(format, sales);
  return switch (project.budget) {
    final budget? => l10n.projectsSalesOf(shown, projectMoney(format, budget)),
    null => l10n.projectsSalesNoBudget(shown),
  };
}

/// [instant] on the business's wall clock ([calendar], from its context; UTC until it is read).
DateTime projectWall(WorkspaceCalendar? calendar, DateTime instant) => businessWallOf(calendar, instant);

/// The business's calendar day at [now].
DateTime projectToday(WorkspaceCalendar? calendar, DateTime now) => businessDayOf(calendar, now);

/// [hour]:[minute] on [day] on the business's clock.
DateTime projectAt(WorkspaceCalendar? calendar, DateTime day, int hour, int minute) =>
    businessAt(calendar, day.year, day.month, day.day, hour, minute);
