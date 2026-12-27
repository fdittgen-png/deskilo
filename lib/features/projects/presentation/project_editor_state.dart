// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects editor works on and holds while it is open: the request it was opened with, the typed fields, the
// choices, what is wrong with them and the draft they describe. The checks are the domain's (project_rules.dart).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;
import 'package:flutter/material.dart';

import '../../../core/format/decimal_input.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/project_change.dart';
import '../application/project_filing.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_dates.dart';
import '../domain/project_draft.dart';
import '../domain/project_milestone_pick.dart';
import '../domain/project_rules.dart';
import '../domain/project_time.dart';
import 'project_editor_names.dart';
import 'project_editor_request.dart';
import 'project_words.dart';
import 'project_worker_choice.dart';

export 'project_editor_names.dart';
export 'project_editor_request.dart';

/// What the editor holds while it is open: the typed fields and the choices.
class ProjectEditorState {
  ProjectEditorState(this.request, this.calendar, {required this.decimals})
    : filing = ProjectFiling(request.id),
      day = request.day,
      project = request.scope.active {
    if (request.project case final changed?) fill(changed);
    final event = request.event;
    if (event == null) return;
    day = DateTime.parse(event.day);
    final at = event.atTime;
    if (at != null) this.at = TimeOfDay.fromDateTime(projectWall(calendar, at));
    fields[ProjectField.minutes].text = projectTimeInput(event.minutes);
    // time has no place of its own, so its note says where the event was
    fields[ProjectField.label].text = [event.label, ?event.place].join(', ');
  }

  final ProjectEditorRequest request;

  /// The decimals of the business's currency: the most an amount may have.
  final int decimals;

  /// What earlier presses of Save came to, kept while the form is open.
  final ProjectFiling filing;

  /// The project changed as the form was filled with it, and what earlier presses of Save came to; null for a new record.
  ProjectChange? change;

  /// The project changed, as the form was filled with it; null for a new record.
  Project? get held => change?.opened;

  /// What somebody else changed too, found at the last press of Save: nothing was saved then.
  Set<ProjectPart> alsoChanged = const {};

  /// Counts how often the form was filled. Its fields are built anew each time, so a date that could not be read goes too.
  int fills = 0;

  /// The fields the server refused at the last press of Save, by their key.
  FieldErrors refused = const {};

  /// The business's calendar, from its context: a start and its wall time are on its clock.
  final WorkspaceCalendar? calendar;
  final fields = FormControllers();

  /// What a sale is of; empty for every other kind.
  final goods = ProjectGoods();

  /// The milestone the entry is for: at first the one of the event that becomes time.
  late final milestone = ProjectMilestonePick(request.event?.milestone);
  DateTime day;

  /// The project's last day; it stays when the start changes.
  DateTime? end;

  /// What is wrong with the text typed as the start and as the end; the day read last is kept beside it.
  DateInputProblem? startProblem, endProblem;
  bool startMissing = false;
  TimeOfDay? at;
  String? project, supplier, customer;

  /// Who does the entry, once somebody was chosen; before that the form starts as [ProjectWorkerOffer] says.
  ProjectDoer? doer;

  /// The member the server refused as no longer active: not offered again.
  String? gone;

  /// Whether a member joins the team (true) or a supplier, once that was chosen.
  bool? byMember;

  /// A project's service category, picked: its id and its label.
  ({String id, String label})? category;

  /// The text a changed project kept from before that names no category:
  /// shown in the field, and filed again until a category is picked.
  String? unlinked;

  /// The member who leads the project, null for nobody, and the VAT rate of its drafts, null for the usual one.
  String? lead, vatRateId;
  ProjectSupply supply = ProjectSupply.general;

  /// The country a building abroad stands in, null for one at home, and whether the customer owes the VAT there.
  String? placeCountry;
  bool placeVatReviewed = false;
  ProjectDurationUnit unit = ProjectDurationUnit.days;

  /// The length was given last, not the end: a change of its unit then moves the end.
  bool _lengthGiven = false;

  ProjectKind get kind => request.kind;

  /// Fills the form with [p], the project changed, as it stands now. What was typed or chosen is gone.
  void fill(Project p) {
    change = ProjectChange(p);
    fills++;
    alsoChanged = const {};
    refused = const {};
    fields[ProjectField.label].text = p.title;
    category = switch (p.categoryId) {
      final id? => (id: id, label: p.category),
      null => null,
    };
    unlinked = category == null && p.category.isNotEmpty ? p.category : null;
    customer = p.customer;
    startProblem = endProblem = null;
    startMissing = _lengthGiven = false;
    day = DateTime.parse(p.starts);
    end = switch (p.ends) {
      final e? => DateTime.parse(e),
      null => null,
    };
    _sayDuration();
    fields[ProjectField.hours].text = switch (p.hours) {
      final h? => projectNumberInput(h),
      null => '',
    };
    fields[ProjectField.budget].text = _amountInput(p.budget);
    fields[ProjectField.costBudget].text = _amountInput(p.costBudget);
    lead = p.lead;
    supply = p.supply;
    vatRateId = p.vatRateId;
    placeCountry = p.placeCountry;
    placeVatReviewed = p.placeVatReviewed;
  }

  /// [amount] as its field holds it; empty for none.
  static String _amountInput(ExactDecimal? amount) => amount == null ? '' : projectAmountText(amount);

  /// The projects and the work the form suggests from: those of the page it was opened on, and once a project is picked on a
  /// page without one, that project's work.
  late ProjectBook book = request.scope.book;

  /// Whether the server keeps who leads a project, its kind of service, its VAT rate and its cost budget.
  bool get keepsFacts => book.keepsFacts;

  /// Whether it is asked where a building stands: for work on one, by a server that keeps it.
  bool get asksPlace => supply == ProjectSupply.property && book.keepsPlace;

  /// Whether the server says who does what: the form then asks it, and an event may have no hour.
  bool get knowsTeam => book.knowsTeam;

  /// Whether the project holds another kind of service or VAT rate than the usual one.
  bool get taxedApart => supply != ProjectSupply.general || vatRateId != null;

  /// Whether one of the fields that are folded away holds something.
  bool get holdsMore =>
      category != null || unlinked != null || lead != null || taxedApart || fields.text(ProjectField.costBudget).isNotEmpty;

  /// Keeps [day] as the first day. The end stays where it is and the duration follows.
  void changeStart(DateTime day) {
    this.day = day;
    _sayDuration();
  }

  /// Keeps [day] as the last day, null for an open end; the duration follows.
  void changeEnd(DateTime? day) {
    _lengthGiven = false;
    end = day;
    _sayDuration();
  }

  /// Takes the typed duration: the end follows, and an empty duration leaves it open. One that is no whole number is
  /// said under its field and moves nothing.
  void changeDuration() {
    final text = fields.text(ProjectField.duration);
    final count = int.tryParse(text) ?? 0;
    if (text.isNotEmpty && count <= 0) return;
    _lengthGiven = true;
    endProblem = null;
    end = text.isEmpty ? null : projectEnd(day, count, unit);
  }

  /// Keeps [unit]. A duration given last is now counted in it; an end given last stays, and is counted in it where it
  /// can be.
  void changeUnit(ProjectDurationUnit unit) {
    this.unit = unit;
    if (_lengthGiven) return changeDuration();
    final until = end;
    final count = until == null ? null : projectDuration(day, until, unit);
    fields[ProjectField.duration].text = count == null ? '' : '$count';
  }

  /// Writes how long the project lasts, in its unit where that is a whole number, else in days.
  void _sayDuration() {
    final until = end;
    if (until == null) return fields[ProjectField.duration].clear();
    var count = projectDuration(day, until, unit);
    if (count == null) {
      unit = ProjectDurationUnit.days;
      count = projectDuration(day, until, unit);
    }
    fields[ProjectField.duration].text = count == null ? '' : '$count';
  }

  /// Time and events take how long they last and a start time.
  bool get timed => kind == ProjectKind.time || kind == ProjectKind.event;

  /// Time and sales carry the customer's price; their supplier is optional.
  bool get sold => kind == ProjectKind.time || kind == ProjectKind.sale;

  /// Every kind but a project and an event names a supplier.
  bool get supplied => kind != ProjectKind.project && kind != ProjectKind.event;

  /// What the supplier asks has its field on time, sales and purchases; a partner names none.
  bool get costed => supplied && kind != ProjectKind.partner;

  /// The cost the form put in the field itself, from the supplier's last work.
  String _suggestedCost = '';

  /// Keeps [id] as the supplier, null for the person's own work. A time's cost then starts at what the supplier asked
  /// last; one the person typed stays.
  void chooseSupplier(String? id) {
    supplier = id;
    final cost = fields[ProjectField.cost];
    if (kind != ProjectKind.time || cost.text != _suggestedCost) return;
    final last = id == null ? null : book.lastHourlyCost(id, project: project);
    cost.text = _suggestedCost = last == null ? '' : projectAmountText(last);
  }

  /// Whether a sale is asked how much it is of: a server that says how far the work is also keeps that.
  bool get counted => kind == ProjectKind.sale && book.knowsStates;

  /// Whether the price in the field is the person's own.
  bool get priceIsTyped => switch (fields.text(ProjectField.sell)) {
    '' => false,
    final text => text != goods.filledPrice,
  };

  /// Makes the sale one of the item [id], called [name] and counted in [unit]; without one, of nothing from the stock.
  /// The name and the price the form filled in before go; typed ones stay.
  void sell({String? id, String? name, String? unit}) {
    if (id == goods.item) return;
    final label = fields[ProjectField.label];
    if (label.text.trim() == goods.filledLabel) label.text = goods.filledLabel = name ?? '';
    goods
      ..item = id
      ..variant = null
      ..unit = unit;
    fillPrice(null);
    if (id != null) startQuantity();
  }

  /// Puts [price] into its field, empty for none, unless the person typed one; [unread] when it could not be read.
  void fillPrice(ExactDecimal? price, {bool unread = false}) {
    goods
      ..asked += 1
      ..priceUnread = unread;
    if (priceIsTyped) return;
    fields[ProjectField.sell].text = goods.filledPrice = _amountInput(price);
  }

  /// One of it, while no quantity is typed.
  void startQuantity() {
    final field = fields[ProjectField.quantity];
    if (field.text.trim().isEmpty) field.text = '1';
  }

  /// The number typed under [key]; null while it is none the form would file.
  ExactDecimal? amountIn(String key) {
    final most = key == ProjectField.quantity ? _quantityDecimals : decimals;
    if (projectFieldProblem(fields[key].text, decimals: most) != null) return null;
    return ExactDecimal.parse(projectNumberText(fields.text(key)));
  }

  /// Whether the last day lies before the first.
  bool get endsBeforeStart => end?.isBefore(day) ?? false;

  /// The start the chosen day and time make in the workspace's zone.
  DateTime? get start => switch (at) {
    final t? => projectAt(calendar, day, t.hour, t.minute),
    null => null,
  };

  /// An event needs a start where the server does not know one without; a start must exist on that day in the zone.
  bool get timeValid {
    final s = start;
    if (s == null) return kind != ProjectKind.event || knowsTeam;
    final t = at!;
    return projectWall(calendar, s) == DateTime(day.year, day.month, day.day, t.hour, t.minute);
  }

  /// The problem of every shown field, by its key. [customers] are the ids offered, once they were read: a customer archived
  /// while the form was open is chosen again. [worker] is what the form asks of who does the entry, null for a kind nobody
  /// is asked for.
  FieldErrors problems(AppLocalizations l10n, {Set<String>? customers, ProjectWorkerOffer? worker}) {
    final errors = <String, String>{};
    void check(String key, {bool optional = false, bool whole = false, int? decimals}) {
      final problem = projectFieldProblem(fields[key].text, optional: optional, whole: whole, decimals: decimals);
      if (problem != null) errors[key] = projectProblemText(l10n, problem, decimals: decimals ?? 0);
    }

    check(ProjectField.label);
    if (startProblem case final p?) {
      errors[ProjectField.start] = dateInputProblemText(l10n, p);
    } else if (startMissing) {
      errors[ProjectField.start] = l10n.dateFieldRequired;
    }
    if (kind == ProjectKind.project) {
      if (endProblem case final p?) {
        errors[ProjectField.end] = dateInputProblemText(l10n, p);
      } else if (endsBeforeStart) {
        errors[ProjectField.end] = l10n.projectsEndBeforeStart;
      }
      if (customer == null || customers?.contains(customer) == false) {
        errors[ProjectField.customer] = l10n.projectsChooseCustomer;
      }
      check(ProjectField.budget, optional: true, decimals: decimals);
      check(ProjectField.costBudget, optional: true, decimals: decimals);
      check(ProjectField.duration, optional: true, whole: true);
      final hours = plannedHoursProblem(fields[ProjectField.hours].text, decimals: _hourDecimals);
      if (hours != null) errors[ProjectField.hours] = projectProblemText(l10n, hours);
    }
    if (kind == ProjectKind.event && project == null) {
      errors[ProjectField.project] = l10n.projectsChooseProject;
    }
    if (kind == ProjectKind.event && fields.text(ProjectField.place).length > longestProjectPlace) {
      errors[ProjectField.place] = l10n.projectsTooLong(longestProjectPlace);
    }
    if (timed && readProjectMinutes(fields.text(ProjectField.minutes)) == null) {
      errors[ProjectField.minutes] = l10n.projectsTimeUnread;
    }
    if (sold) check(ProjectField.sell, decimals: decimals);
    if (counted) check(ProjectField.quantity, optional: true, decimals: _quantityDecimals);
    errors.addAll(_nobodyChosen(l10n, worker));
    if (costed) check(ProjectField.cost, optional: supplier == null, decimals: decimals);
    if (!timeValid) errors[ProjectField.at] = l10n.projectsTimeInvalid;
    return errors;
  }

  /// The member or the supplier the entry still needs, as [worker] says which of the two joins the team; empty when it needs
  /// none.
  FieldErrors _nobodyChosen(AppLocalizations l10n, ProjectWorkerOffer? worker) {
    if (worker != null && worker.needed) return {ProjectField.worker: l10n.projectsChooseMember};
    if (worker != null && worker.byMember) return const {};
    // a cost is somebody's: the person's own work has none
    final needed = kind == ProjectKind.partner || costed && (!sold || _amount(ProjectField.cost) != null);
    return supplier == null && needed ? {ProjectField.supplier: l10n.projectsChooseSupplier} : const {};
  }

  /// The field [refusal] is about and what to say under it; empty when the form shows no such field, as [worker] says it
  /// of who does the entry.
  FieldErrors refusalAt(AppLocalizations l10n, ProjectRefusal? refusal, {ProjectWorkerOffer? worker}) {
    // a country beside another kind of service is said at the kind: the country has no field then
    final misplaced = refusal?.field == RefusedField.placeCountry && !asksPlace;
    final key = misplaced ? ProjectField.supply : _fieldOf[refusal?.field];
    if (refusal == null || key == null) return const {};
    if (key == ProjectField.worker && worker?.shown != true) return const {};
    final text = _refusalText(l10n, key, refusal);
    return text == null ? const {} : {key: text};
  }

  /// The server's names of what a person types, and the field each is typed in.
  static const _fieldOf = {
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

  /// What to say of [refusal] under the field [key], in the words the form's own check uses where it has one; null for
  /// a reason it does not know.
  String? _refusalText(AppLocalizations l10n, String key, ProjectRefusal refusal) => switch ((key, refusal.reason)) {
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
    (_, 'too_long') => l10n.projectsTooLong(_longest(key)),
    (_, 'too_large') => l10n.projectsTooLarge,
    (ProjectField.hours, 'not_positive') => l10n.projectsHoursPositive,
    (_, 'not_positive' || 'precision') => l10n.projectsAmount(refusal.digits ?? decimals),
    _ => null,
  };

  /// The most characters the text field [key] may hold: a category's name, a project's or an entry's.
  int _longest(String key) => switch (key) {
    ProjectField.category => 60,
    ProjectField.place => longestProjectPlace,
    _ => kind == ProjectKind.project ? 90 : 180,
  };

  /// The decimals planned hours are kept with.
  static const _hourDecimals = 2;

  /// The decimals a quantity is kept with, as on the line of an invoice.
  static const _quantityDecimals = 6;

  String? _amount(String key) {
    final v = fields.text(key);
    return v.isEmpty ? null : projectNumberText(v);
  }

  /// The project the fields describe.
  ProjectDraft projectDraft() {
    // work of another kind stands nowhere: what was chosen before is filed as none
    final placed = supply == ProjectSupply.property ? placeCountry : null;
    return ProjectDraft(
      id: request.id,
      title: fields.text(ProjectField.label),
      category: category?.label ?? unlinked,
      categoryId: category?.id,
      customer: customer,
      starts: day,
      ends: end,
      hours: parseDecimalInput(fields.text(ProjectField.hours), grouping: false),
      budget: _amount(ProjectField.budget),
      lead: lead,
      supply: supply,
      vatRateId: vatRateId,
      costBudget: _amount(ProjectField.costBudget),
      placeCountry: placed,
      placeVatReviewed: placed != null && placeVatReviewed,
    );
  }

  /// The entry the fields describe, done by who [worker] says. A supplier chosen before a member joined the team is none
  /// of it.
  ProjectEntryDraft entryDraft(ProjectWorkerOffer? worker) => ProjectEntryDraft(
    id: request.id,
    kind: kind,
    project: project,
    label: fields.text(ProjectField.label),
    day: day,
    atTime: start,
    minutes: timed ? readProjectMinutes(fields.text(ProjectField.minutes))! : 1,
    supplier: worker?.byMember ?? false ? null : supplier,
    sell: _amount(ProjectField.sell),
    costNet: supplier == null ? null : _amount(ProjectField.cost),
    doer: worker?.doer,
    quantity: counted ? _amount(ProjectField.quantity) : null,
    unit: goods.unit,
    item: goods.item,
    variant: goods.variant,
    milestone: milestone.picked ? milestone : null,
    place: kind == ProjectKind.event && fields.text(ProjectField.place).isNotEmpty ? fields.text(ProjectField.place) : null,
  );
}
