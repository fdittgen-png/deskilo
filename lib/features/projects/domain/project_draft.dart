// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects editor files. Amounts stay the decimal text the person
// typed (point-separated); the server reads them as numbers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project.dart';
import 'project_amount.dart' show projectAmountText;
import 'project_dates.dart' show projectDay;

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

  /// The facts filed with it; the server leaves the others as they are.
  final Set<ProjectFact> sent;

  /// What it holds of [fact], as the server takes it.
  String? fact(ProjectFact fact) => switch (fact) {
    ProjectFact.lead => lead,
    ProjectFact.supply => supply.name,
    ProjectFact.vatRate => vatRateId,
    ProjectFact.costBudget => costBudget,
  };

  /// The facts that differ from [opened], the project the form opened on; without one, those a person chose for a new
  /// project.
  Set<ProjectFact> changedFacts(Project? opened) {
    final before = opened == null ? null : ProjectDraft.of(opened);
    return {
      for (final f in ProjectFact.values)
        if (fact(f) != (before == null ? _unchosen(f) : before.fact(f))) f,
    };
  }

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
  );

  /// [amount] as a field holds it; null for none.
  static String? _amountText(ExactDecimal? amount) => amount == null ? null : projectAmountText(amount);

  /// The project as it stands [now], with only the fields a person changed in the form that opened on [opened]. What
  /// they left alone keeps the value it has now, whoever gave it. The server takes a project whole, so this is how one
  /// changed field is filed as one. The category is its id and its label, changed together. Of the [ProjectFact]s only
  /// the changed ones are sent at all.
  ProjectDraft changedOn({required Project opened, required Project now}) {
    final before = ProjectDraft.of(opened);
    final kept = ProjectDraft.of(now);
    final categoryChanged = categoryId != before.categoryId || category != before.category;
    return ProjectDraft(
      id: id,
      title: title != before.title ? title : kept.title,
      category: categoryChanged ? category : kept.category,
      categoryId: categoryChanged ? categoryId : kept.categoryId,
      customer: customer != before.customer ? customer : kept.customer,
      starts: _day(starts) != _day(before.starts) ? starts : kept.starts,
      ends: _day(ends) != _day(before.ends) ? ends : kept.ends,
      hours: hours != before.hours ? hours : kept.hours,
      budget: budget != before.budget ? budget : kept.budget,
      lead: lead,
      supply: supply,
      vatRateId: vatRateId,
      costBudget: costBudget,
      sent: changedFacts(opened),
    );
  }

  /// [day] without its time, to compare two dates by.
  static String? _day(DateTime? day) => day == null ? null : projectDay(day);
}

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
    this.costNet,
  });

  final String id, label;
  final ProjectKind kind;
  final String? project;
  final DateTime day;
  final int minutes;
  final DateTime? atTime;
  final String? supplier, sell;

  /// What the supplier asks before VAT.
  final String? costNet;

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
    costNet: costNet,
  );
}

/// The sales draft of an entry: [issued] is its invoice once it was issued;
/// [draft] is the draft as the invoice editor opens it otherwise.
typedef ProjectDraftOpening = ({String? issued, Map<String, Object?> draft});
