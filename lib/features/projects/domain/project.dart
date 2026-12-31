// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A freelance project and what is recorded on it: scheduled events, billable
// time, sales, purchases and the partners who work on it. Days are the
// server's `yyyy-mm-dd` strings, so they compare as text.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project_booking.dart';
import 'project_milestone_day.dart';

/// What one editor files: a project, or one kind of entry on a project.
enum ProjectKind {
  project('Project'),
  event('Event'),
  time('Time'),
  sale('Sale'),
  purchase('Purchase'),
  partner('Partner'),

  /// A kind of entry a newer server names and this app does not know: it is shown and offers nothing.
  unknown('');

  const ProjectKind(this.wire);

  /// The server's name of the kind; of an entry it is the name of the value with a capital.
  final String wire;

  /// The kinds a person adds to an open project, in the order offered.
  static const added = [time, sale, purchase, partner, event];
}

/// The unit a project's planned length is given in.
enum ProjectDurationUnit { days, weeks, months }

/// What a project supplies. It decides which country's VAT applies for a customer abroad.
enum ProjectSupply {
  /// Services as most are.
  general,

  /// Work on a building or on land.
  property;

  /// The kind the server calls [wire]; none, or a word this app does not know, reads as general.
  static ProjectSupply of(String? wire) => wire == property.name ? property : general;
}

/// How far a time or a sale is on its way to an invoice.
enum ProjectEntryState {
  /// It may go on an invoice.
  ready('ready'),

  /// It is on a draft that was not issued yet.
  inReview('in_review'),

  /// It is on an issued invoice.
  invoiced('invoiced'),

  /// It was said that nobody is billed for it.
  notBillable('not_billable'),

  /// A state a newer server names and this app does not know: it offers nothing, so that nothing is invoiced twice.
  unknown('');

  const ProjectEntryState(this.wire);

  /// The server's name of it.
  final String wire;

  /// The state the server calls [wire]; null when it says none.
  static ProjectEntryState? of(String? wire) =>
      wire == null ? null : values.firstWhere((s) => s.wire == wire, orElse: () => unknown);
}

/// The facts of a project a server of before knows nothing of. Each is sent only when the person changed it, so one that
/// could not be chosen today stands in the way of no other change.
enum ProjectFact {
  lead('lead'),
  supply('supply'),
  vatRate('vat_rate_id'),
  costBudget('cost_budget'),
  placeCountry('place_country'),
  placeVatReviewed('place_vat_reviewed');

  const ProjectFact(this.wire);

  /// The server's name of it.
  final String wire;
}

/// A project of one customer, with its period and its optional limits.
class Project {
  const Project({
    required this.id,
    required this.title,
    required this.category,
    required this.customer,
    required this.starts,
    this.categoryId,
    this.ends,
    this.hours,
    this.budget,
    this.lead,
    this.supply = ProjectSupply.general,
    this.vatRateId,
    this.costBudget,
    this.revision,
    this.closedOn,
    this.knowsClosing = false,
    this.placeCountry,
    this.placeVatReviewed = false,
    this.knowsPlace = false,
  });

  final String id, title, starts;

  /// The label of the project's category, or the text kept from before; empty when the project has none.
  final String category;

  /// The service category the project is grouped under; null for a text kept from before that names none of them.
  final String? categoryId;

  /// The billing customer's subject id.
  final String? customer;

  /// The last day, included; null while the project is open-ended.
  final String? ends;

  /// The planned hours; null means no limit.
  final num? hours;

  /// The net sales budget; null means no limit.
  final ExactDecimal? budget;

  /// The id of the member who leads it; null for nobody.
  final String? lead;
  final ProjectSupply supply;

  /// The VAT rate its drafts carry; null for the business's usual rate.
  final String? vatRateId;

  /// What it may cost before VAT; null means no limit, or that the person may not see it.
  final ExactDecimal? costBudget;

  /// Counts its changes; null from a server that does not know a project's [ProjectFact]s.
  final int? revision;

  /// The day it was closed, `yyyy-mm-dd`; null while it is open.
  final String? closedOn;

  /// Whether the server says if the project is closed: one of before does not, and closes none.
  final bool knowsClosing;

  /// The country the building stands in that is worked on; null for the business's own, and for another kind of service.
  final String? placeCountry;

  /// Whether the business said that the customer owes the VAT in that country.
  final bool placeVatReviewed;

  /// Whether the server keeps where a building stands: one of before does not.
  final bool knowsPlace;

  /// It takes no new work and no invoice until it is opened again.
  bool get closed => closedOn != null;
}

/// Who does an entry: one of the business's members by id, or nobody yet.
typedef ProjectDoer = ({String? member});

/// One entry on a project.
class ProjectEntry {
  const ProjectEntry({
    required this.id,
    required this.project,
    required this.kind,
    required this.label,
    required this.day,
    required this.minutes,
    this.atTime,
    this.place,
    this.supplier,
    this.sell,
    this.sellGross = false,
    this.sellNet,
    this.cost,
    this.costNet,
    this.invoice,
    this.bill,
    this.recordedBy,
    this.kindName = '',
    this.doer,
    this.doneOn,
    this.state,
    this.quantity,
    this.unit,
    this.item,
    this.variant,
    this.booking,
    this.milestone,
  });

  final String id, project, label, day;

  /// The kind as the server names it: what an entry of a kind this app does not know is called.
  final String kindName;

  /// The account of the person who recorded it (the server's stamp of who filed the entry); null when not known.
  final String? recordedBy;
  final ProjectKind kind;
  final int minutes;

  /// Who does it, or who is on the team by it; null when the server does not say, as one of before does not.
  final ProjectDoer? doer;

  /// The day an event was done, `yyyy-mm-dd`; null while it is open.
  final String? doneOn;

  /// How far a time or a sale is; null for any other kind, and when the server does not say, as one of before does not.
  final ProjectEntryState? state;

  /// How much a sale is of, in its [unit]; null when it is sold as one.
  final ExactDecimal? quantity;

  /// The code of the unit the price of a sale is for; null when none was said.
  final String? unit;

  /// The ids of the business's item a sale is of, and of its variant.
  final String? item, variant;

  /// The booking of a place it was made of; null for an entry without one.
  final ProjectBooking? booking;

  /// The id of the milestone it is for; null for none.
  final String? milestone;

  /// When it shows on the calendar; null for an entry with no time.
  final DateTime? atTime;

  /// Where an event takes place, as it was typed; null where nobody said it.
  final String? place;
  final String? supplier;

  /// The customer's price as it was typed: per hour for time, for one unit of a sale. It is one before VAT unless [sellGross].
  final ExactDecimal? sell;

  /// Whether [sell] has the VAT in it.
  final bool sellGross;

  /// What an entry with [sellGross] comes to before VAT, in the smallest unit of the business's money, as the server reckons
  /// the line of its invoice; null for a price before VAT, and where the server did not say it.
  final int? sellNet;

  /// What the supplier asks, per hour for time and for one unit of a sale: [costNet] before VAT, or [cost] with VAT on an entry from before.
  final ExactDecimal? cost, costNet;

  /// The sales draft and the supplier bill made from it, once made.
  final String? invoice, bill;

  /// The id of the member who does it; null for nobody, and when the server does not say.
  String? get worker => doer?.member;

  /// The event was done.
  bool get done => doneOn != null;

  /// It lasts a time; a sale, a purchase and a person have none.
  bool get timed => kind == ProjectKind.time || kind == ProjectKind.event;

  /// No document was made from it yet.
  bool get open => invoice == null && bill == null;

  /// It may go on an invoice of its project: time or a sale that is ready, also when its supplier's bill was made
  /// already. Where the server says no state, no document may have been made from it.
  bool get invoiceable =>
      (kind == ProjectKind.time || kind == ProjectKind.sale) &&
      (state == null ? open : state == ProjectEntryState.ready);

  /// Whether it is time without a price: nobody is billed for it until it gets one.
  bool get unpriced => kind == ProjectKind.time && sell == null;

  /// A draft may be made from it: a sales draft, or the bill of its supplier that is still missing.
  bool get draftable => switch (kind) {
    ProjectKind.purchase => open,
    ProjectKind.time || ProjectKind.sale =>
      invoiceable || state != null && state != ProjectEntryState.unknown && supplier != null && bill == null,
    _ => false,
  };

  /// It may be taken out again: it stands on no document, and this app knows what it is.
  bool get removable =>
      kind != ProjectKind.unknown &&
      switch (state) {
        null => open,
        ProjectEntryState.ready || ProjectEntryState.notBillable => bill == null,
        ProjectEntryState.inReview || ProjectEntryState.invoiced || ProjectEntryState.unknown => false,
      };

  /// A scheduled event of the business's own that may become billable time.
  bool get loggable => open && kind == ProjectKind.event && supplier == null;

  /// Billing it makes a supplier bill beside the sales draft.
  bool get makesBothDrafts => supplier != null && bill == null && invoiceable;
}

/// Time a member recorded that counts for nothing yet: it waits for a decision, or was [returned] to them.
typedef ProjectWaitingTime = ({ProjectEntry entry, bool returned});

/// What a page read of a workspace's projects: the projects, the entries of one of them or of some days, or both.
class ProjectBook {
  const ProjectBook({
    this.projects = const [],
    this.entries = const [],
    this.waiting = const [],
    this.lastCosts = const {},
    this.milestones = const [],
  });

  final List<Project> projects;

  /// The entries that count.
  final List<ProjectEntry> entries;

  /// The members' time that does not count yet: kept apart from [entries], so no total and no invoice ever holds it.
  final List<ProjectWaitingTime> waiting;

  /// What each supplier asked last for an hour before VAT, on any project of the workspace, by the supplier's id. Empty for
  /// a person who may not see it.
  final Map<String, ExactDecimal> lastCosts;

  /// The milestones due on the days asked for, of any project, archived ones left out.
  final List<ProjectMilestoneDay> milestones;

  /// These projects with the entries of [work], which was read apart from them.
  ProjectBook withWork(ProjectBook work) =>
      ProjectBook(
        projects: projects,
        entries: work.entries,
        waiting: work.waiting,
        lastCosts: work.lastCosts,
        milestones: work.milestones,
      );

  /// The time on [project] that does not count yet, what waits before what was returned.
  List<ProjectWaitingTime> waitingOf(String project) {
    final own = waiting.where((t) => t.entry.project == project);
    return [...own.where((t) => !t.returned), ...own.where((t) => t.returned)];
  }

  /// Whether the server keeps the [ProjectFact]s: a project read without a revision says it does not.
  bool get keepsFacts => projects.every((p) => p.revision != null);

  /// Whether the server keeps where a building stands.
  bool get keepsPlace => projects.every((p) => p.knowsPlace);

  /// Whether the server says who does what: an entry read without a [ProjectEntry.doer] says it does not. A book without
  /// entries does not tell, and is taken as one that knows.
  bool get knowsTeam => entries.every((e) => e.doer != null);

  /// Whether the server says how far time and sales are: one of them read without a [ProjectEntry.state] says it does not.
  /// A book without any does not tell, and is taken as one that knows.
  bool get knowsStates => entries
      .where((e) => e.kind == ProjectKind.time || e.kind == ProjectKind.sale)
      .every((e) => e.state != null);

  /// The projects that take new work.
  Iterable<Project> get openProjects => projects.where((p) => !p.closed);

  Project? project(String? id) =>
      id == null ? null : projects.where((p) => p.id == id).firstOrNull;

  List<ProjectEntry> entriesOf(String? project) =>
      entries.where((e) => e.project == project).toList();

  /// What [supplier] asked last for an hour before VAT: on [project] when there is such an entry, else on any.
  ExactDecimal? lastHourlyCost(String supplier, {required String? project}) {
    final costs = [
      for (final e in entries)
        if (e.kind == ProjectKind.time && e.supplier == supplier && e.costNet != null) e,
    ]..sort((a, b) => b.day.compareTo(a.day));
    return costs.where((e) => e.project == project).firstOrNull?.costNet ?? lastCosts[supplier];
  }

  /// The entries that show on the calendar between [from] and [to] (half-open): the dated work, a recorded time or
  /// a task with its hour. An entry with no time stays off the calendar, and so does the project itself. With
  /// [recordedBy], only the work that account recorded; with [worker], only the work that member does.
  List<ProjectEntry> timedBetween(DateTime from, DateTime to, {String? recordedBy, String? worker}) => [
    for (final e in entries)
      if (e.atTime case final at? when !at.isBefore(from) && at.isBefore(to))
        if ((recordedBy == null || e.recordedBy == recordedBy) && (worker == null || e.worker == worker)) e,
  ];

  /// The planned events without an hour on the days [within] holds, which the calendar shows as whole days; [recordedBy]
  /// and [worker] narrow them as they do [timedBetween]. Time and sales without an hour are done and stay off.
  List<ProjectEntry> wholeDays(bool Function(DateTime day) within, {String? recordedBy, String? worker}) => [
    for (final e in entries)
      if (e.kind == ProjectKind.event && e.atTime == null && within(DateTime.parse(e.day)))
        if ((recordedBy == null || e.recordedBy == recordedBy) && (worker == null || e.worker == worker)) e,
  ];
}
