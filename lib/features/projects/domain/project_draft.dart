// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects editor files. Amounts stay the decimal text the person
// typed (point-separated); the server reads them as numbers.
import 'project.dart';

/// A project as the editor files it: a new one, or the change of one.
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
}

/// The sales draft of an entry: [issued] is its invoice once it was issued;
/// [draft] is the draft as the invoice editor opens it otherwise.
typedef ProjectDraftOpening = ({String? issued, Map<String, Object?> draft});
