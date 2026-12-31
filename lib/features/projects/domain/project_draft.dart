// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects editor files. Amounts stay the decimal text the person
// typed (point-separated); the server reads them as numbers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import '../../../core/format/decimal_input.dart' show withoutEmptyDecimals;
import 'project.dart';
import 'project_amount.dart' show projectAmountText;
import 'project_dates.dart' show projectDay;
import 'project_milestone_pick.dart';

/// What a person can change of a project, in the order its form shows it.
enum ProjectPart {
  title,
  customer,
  starts,
  ends,
  hours,
  budget,

  /// The service category: its id and its label, changed together.
  category,
  lead([ProjectFact.lead]),
  costBudget([ProjectFact.costBudget]),
  supply([ProjectFact.supply]),
  vatRate([ProjectFact.vatRate]),

  /// Where a building stands and who owes the VAT there, changed together: the word about the VAT is for that country.
  place([ProjectFact.placeCountry, ProjectFact.placeVatReviewed]);

  const ProjectPart([this.facts = const []]);

  /// The later facts it is, sent only when it is changed; none for what every save sends.
  final List<ProjectFact> facts;
}

/// A project as the form files it: a new one, or the change of one.
class ProjectDraft {
  const ProjectDraft({
    required this.id,
    required this.title,
    required this.category,
    required this.categoryId,
    required this.customer,
    required this.starts,
    this.ends,
    this.hours,
    this.budget,
    this.lead,
    this.supply = ProjectSupply.general,
    this.vatRateId,
    this.costBudget,
    this.placeCountry,
    this.placeVatReviewed = false,
    this.sent = const {},
  });

  final String id, title;

  /// The label of the chosen service category, or the text a project kept from before; null for none.
  final String? category;

  /// The chosen service category; null for none, or for a kept text that names none.
  final String? categoryId;
  final String? customer;
  final DateTime starts;
  final DateTime? ends;

  /// The hours planned for the whole project.
  final num? hours;
  final String? budget;

  /// The id of the member who leads it; null for nobody.
  final String? lead;
  final ProjectSupply supply;

  /// The VAT rate its drafts carry; null for the usual one.
  final String? vatRateId;

  /// What it may cost before VAT, as typed; null for no limit.
  final String? costBudget;

  /// The country the building stands in; null for the business's own, and for another kind of service.
  final String? placeCountry;

  /// Whether the customer owes the VAT there.
  final bool placeVatReviewed;

  /// The facts filed with it; the server leaves the others as they are.
  final Set<ProjectFact> sent;

  /// What it holds of [fact], as the server takes it.
  Object? fact(ProjectFact fact) => switch (fact) {
    ProjectFact.lead => lead,
    ProjectFact.supply => supply.name,
    ProjectFact.vatRate => vatRateId,
    ProjectFact.costBudget => costBudget,
    ProjectFact.placeCountry => placeCountry,
    // without a building abroad there is nothing to say about its VAT
    ProjectFact.placeVatReviewed => placeCountry == null ? null : placeVatReviewed,
  };

  /// The facts a person chose for a new project.
  Set<ProjectFact> chosenFacts() => {
    for (final f in ProjectFact.values)
      if (fact(f) != _unchosen(f)) f,
  };

  /// What it holds of [part], as two drafts are compared: a day without its time, an amount without empty decimals.
  Object? _held(ProjectPart part) => switch (part) {
    ProjectPart.title => title,
    ProjectPart.customer => customer,
    ProjectPart.starts => _day(starts),
    ProjectPart.ends => _day(ends),
    ProjectPart.hours => hours,
    ProjectPart.budget => _plain(budget),
    ProjectPart.category => (categoryId, category),
    ProjectPart.lead => lead,
    ProjectPart.costBudget => _plain(costBudget),
    ProjectPart.supply => supply,
    ProjectPart.vatRate => vatRateId,
    ProjectPart.place => (placeCountry, placeCountry != null && placeVatReviewed),
  };

  /// Whether [other] holds the same of [part].
  bool sameIn(ProjectPart part, ProjectDraft other) => _held(part) == other._held(part);

  /// The parts in which it differs from [before].
  Set<ProjectPart> changes(ProjectDraft before) => {
    for (final part in ProjectPart.values)
      if (!sameIn(part, before)) part,
  };

  /// What a new project holds of [fact] before anybody chose it.
  static String? _unchosen(ProjectFact fact) => fact == ProjectFact.supply ? ProjectSupply.general.name : null;

  /// The same project, filed with [facts].
  ProjectDraft sending(Set<ProjectFact> facts) => ProjectDraft(
    id: id,
    title: title,
    category: category,
    categoryId: categoryId,
    customer: customer,
    starts: starts,
    ends: ends,
    hours: hours,
    budget: budget,
    lead: lead,
    supply: supply,
    vatRateId: vatRateId,
    costBudget: costBudget,
    placeCountry: placeCountry,
    placeVatReviewed: placeVatReviewed,
    sent: facts,
  );

  /// What [p] holds, as a form that changes nothing would file it.
  factory ProjectDraft.of(Project p) => ProjectDraft(
    id: p.id,
    title: p.title,
    category: p.category.isEmpty ? null : p.category,
    categoryId: p.categoryId,
    customer: p.customer,
    starts: DateTime.parse(p.starts),
    ends: switch (p.ends) {
      final e? => DateTime.parse(e),
      null => null,
    },
    hours: p.hours,
    budget: _amountText(p.budget),
    lead: p.lead,
    supply: p.supply,
    vatRateId: p.vatRateId,
    costBudget: _amountText(p.costBudget),
    placeCountry: p.placeCountry,
    placeVatReviewed: p.placeVatReviewed,
  );

  /// [amount] as a field holds it; null for none.
  static String? _amountText(ExactDecimal? amount) => amount == null ? null : projectAmountText(amount);

  /// The project as [held] has it, with only the parts of [own] taken from this draft: what the person left alone keeps
  /// the value it has there, whoever gave it. The server takes a project whole, so this is how one changed field is filed
  /// as one. Of the [ProjectFact]s only those of [own] are sent at all.
  ProjectDraft over(ProjectDraft held, Set<ProjectPart> own) {
    ProjectDraft by(ProjectPart part) => own.contains(part) ? this : held;
    return ProjectDraft(
      id: id,
      title: by(ProjectPart.title).title,
      category: by(ProjectPart.category).category,
      categoryId: by(ProjectPart.category).categoryId,
      customer: by(ProjectPart.customer).customer,
      starts: by(ProjectPart.starts).starts,
      ends: by(ProjectPart.ends).ends,
      hours: by(ProjectPart.hours).hours,
      budget: by(ProjectPart.budget).budget,
      lead: by(ProjectPart.lead).lead,
      supply: by(ProjectPart.supply).supply,
      vatRateId: by(ProjectPart.vatRate).vatRateId,
      costBudget: by(ProjectPart.costBudget).costBudget,
      placeCountry: by(ProjectPart.place).placeCountry,
      placeVatReviewed: by(ProjectPart.place).placeVatReviewed,
      sent: {for (final part in own) ...part.facts},
    );
  }

  /// [day] without its time, to compare two dates by.
  static String? _day(DateTime? day) => day == null ? null : projectDay(day);

  /// [amount] without decimals that say nothing, to compare two amounts by.
  static String? _plain(String? amount) => amount == null ? null : withoutEmptyDecimals(amount);
}

/// The most characters the place of an event may have.
const longestProjectPlace = 120;

/// A new entry on a project, or the time a scheduled event becomes (its
/// [id] then is the event's).
class ProjectEntryDraft {
  const ProjectEntryDraft({
    required this.id,
    required this.kind,
    required this.project,
    required this.label,
    required this.day,
    required this.minutes,
    this.atTime,
    this.supplier,
    this.sell,
    this.sellGross = false,
    this.billable = true,
    this.costNet,
    this.doer,
    this.quantity,
    this.unit,
    this.item,
    this.variant,
    this.milestone,
    this.place,
  });

  final String id, label;
  final ProjectKind kind;
  final String? project;
  final DateTime day;
  final int minutes;
  final DateTime? atTime;
  final String? supplier, sell;

  /// Whether [sell] has the VAT in it.
  final bool sellGross;

  /// Whether somebody is billed for it. Time the business works for itself is not: it is filed without its price.
  final bool billable;

  /// What the supplier asks before VAT.
  final String? costNet;

  /// Who does it; null when the form did not ask, so that the server's own rule holds.
  final ProjectDoer? doer;

  /// How much a sale is of, as decimal text; [sell] and [costNet] are then for one [unit] of it.
  final String? quantity;

  /// The code of that unit; null for the one the item is kept in.
  final String? unit;

  /// The ids of the business's item that is sold, and of its variant.
  final String? item, variant;

  /// The milestone picked for it; null where nobody picked, and an event that becomes time then keeps its own.
  final ProjectMilestonePick? milestone;

  /// Where an event takes place; null where nobody said it, and for every other kind.
  final String? place;

  /// The same entry filed under [id].
  ProjectEntryDraft under(String id) => ProjectEntryDraft(
    id: id,
    kind: kind,
    project: project,
    label: label,
    day: day,
    minutes: minutes,
    atTime: atTime,
    supplier: supplier,
    sell: sell,
    sellGross: sellGross,
    billable: billable,
    costNet: costNet,
    doer: doer,
    quantity: quantity,
    unit: unit,
    item: item,
    variant: variant,
    milestone: milestone,
    place: place,
  );
}

/// The sales draft of an entry: [issued] is its invoice once it was issued;
/// [draft] is the draft as the invoice editor opens it otherwise; [bills] are the ids of the supplier's bill drafts the
/// work of the invoice went on.
typedef ProjectDraftOpening = ({String? issued, Map<String, Object?> draft, List<String> bills});
