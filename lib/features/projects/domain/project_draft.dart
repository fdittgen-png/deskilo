// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects editor files. Amounts stay the decimal text the person
// typed (point-separated); the server reads them as numbers.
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
    budget: switch (p.budget) {
      final b? => projectAmountText(b),
      null => null,
    },
  );

  /// The project as it stands [now], with only the fields a person changed in the form that opened on [opened]. What
  /// they left alone keeps the value it has now, whoever gave it. The server takes a project whole, so this is how one
  /// changed field is filed as one. The category is its id and its label, changed together.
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
