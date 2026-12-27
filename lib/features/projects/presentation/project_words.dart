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
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_draft.dart' show ProjectPart;
import '../domain/project_overview.dart' show ProjectNextEvent;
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

/// How far a time or a sale is, as a word: "To invoice", "On a draft", "Invoiced", "Not billable".
String projectEntryStateText(AppLocalizations l10n, ProjectEntryState state) => switch (state) {
  ProjectEntryState.ready => l10n.invoiceTabToInvoice,
  ProjectEntryState.inReview => l10n.projectsSalesOnDraft,
  ProjectEntryState.invoiced => l10n.invoicePageInvoiced,
  ProjectEntryState.notBillable => l10n.projectsNotBillable,
  ProjectEntryState.unknown => l10n.mySessionsStateUnknown,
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
  ProjectPart.place => l10n.buildingPlaceCountry,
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
/// was refused, by its reason when somebody closed the project.
String projectFailureText(AppLocalizations l10n, Object error) => switch (error) {
  _ when writeMayBeSaved(error) => l10n.projectsNoAnswer,
  _ when projectClosed(error) => l10n.projectsClosedNow,
  _ => guardedFailureText(l10n, error, otherwise: l10n.projectsChangeRefused),
};

/// What to say of an act on an event that failed with [error] because somebody was faster: it was taken out, logged as
/// time or done. Null for any other reason.
String? projectEventFailureText(AppLocalizations l10n, Object error) => switch (error) {
  _ when projectEntryGone(error) => l10n.projectsEventGone,
  _ when projectEventLogged(error) => l10n.projectsEventLogged,
  _ when projectEventDone(error) => l10n.projectsEventDone,
  _ => null,
};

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
  final at? => projectClock(calendar, at),
  null => '',
};

/// The workspace's wall-clock time (`HH:mm`) of [at].
String projectClock(WorkspaceCalendar? calendar, DateTime at) => projectWall(calendar, at).toString().substring(11, 16);

/// The name of the customer of [project], from [customers]: that it has none is said, and a name that could not be read
/// is left out.
String projectCustomerText(AppLocalizations l10n, Project project, Map<String, String> customers) =>
    project.customer == null ? l10n.projectsNoCustomer : customers[project.customer] ?? '';

/// When [project] runs, its days as [format] writes them: "13 Dec 2026 – 20 Jan 2027", "13 Dec 2026, open end".
String projectPeriodText(AppLocalizations l10n, AppFormat format, Project project) => switch (project.ends) {
  final ends? => l10n.projectsPeriod(format.isoDay(project.starts), format.isoDay(ends)),
  null => l10n.projectsOpenEnd(format.isoDay(project.starts)),
};

/// Whom [project] is for: its customer, and its category when it has one.
String projectWhoText(AppLocalizations l10n, Project project, ProjectContacts contacts) => [
  projectCustomerText(l10n, project, contacts.customers),
  project.category,
].where((part) => part.isNotEmpty).join(' · ');

/// One line about [project]: its customer, its category when it has one, its period, and that it is closed.
String projectSummary(AppLocalizations l10n, AppFormat format, Project project, ProjectContacts contacts) => [
  projectWhoText(l10n, project, contacts),
  projectPeriodText(l10n, format, project),
  ?projectClosedText(l10n, format, project),
].where((part) => part.isNotEmpty).join(' · ');

/// The day [project] was closed: "Closed on 21 Dec 2026"; null while it is open.
String? projectClosedText(AppLocalizations l10n, AppFormat format, Project project) => switch (project.closedOn) {
  final day? => l10n.projectsClosedOn(format.isoDay(day)),
  null => null,
};

/// Where [project] stands in time on the day [today]: "Starts on 3 Feb 2027", "Runs until 23 Feb 2027", "Runs, open
/// end", "Ended on 30 Jun 2026". A closed one says only that: "Closed on 21 Dec 2026".
String projectStateText(AppLocalizations l10n, AppFormat format, Project project, String today) {
  if (projectClosedText(l10n, format, project) case final closed?) return closed;
  if (project.starts.compareTo(today) > 0) return l10n.projectsStartsOn(format.isoDay(project.starts));
  return switch (project.ends) {
    null => l10n.projectsRunsOpen,
    final ends when ends.compareTo(today) < 0 => l10n.projectsEndedOn(format.isoDay(ends)),
    final ends => l10n.projectsRunsUntil(format.isoDay(ends)),
  };
}

/// The next event of a project: "Next: Review, 26 Dec 2026, 09:00, 1 h", without the hour for an event that has none.
String projectNextText(AppLocalizations l10n, AppFormat format, WorkspaceCalendar? calendar, ProjectNextEvent next) {
  final day = format.isoDay(next.day), length = projectTimeText(l10n, format, next.minutes);
  return switch (next.atTime) {
    final at? => l10n.projectsNextEvent(next.label, day, format.wallTime(projectWall(calendar, at)), length),
    null => l10n.projectsNextDayEvent(next.label, day, length),
  };
}

/// What an entry is called: "Time · Illustration".
String projectEntryName(AppLocalizations l10n, ProjectEntry e) =>
    l10n.projectsEntryTitle(projectKindName(l10n, e.kind, given: e.kindName), e.label);

/// [instant] on the business's wall clock ([calendar], from its context; UTC until it is read).
DateTime projectWall(WorkspaceCalendar? calendar, DateTime instant) => businessWallOf(calendar, instant);

/// The business's calendar day at [now].
DateTime projectToday(WorkspaceCalendar? calendar, DateTime now) => businessDayOf(calendar, now);

/// [hour]:[minute] on [day] on the business's clock.
DateTime projectAt(WorkspaceCalendar? calendar, DateTime day, int hour, int minute) =>
    businessAt(calendar, day.year, day.month, day.day, hour, minute);
