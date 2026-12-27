// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The milestones of a project, without widgets: what a project reaches on its way, how much of the whole each one is, and
// whose price is one line on an invoice. The rules are the server's; the app asks them before it sends.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project.dart';
import 'project_milestone_day.dart';

export 'project_milestone_day.dart';

/// The one line the price of a milestone put among the work of its project: its [id], how far it is, and the [draft] it
/// stands on.
typedef ProjectMilestoneLine = ({String id, ProjectEntryState? state, String? draft});

/// What a person does with a milestone that stands, beside changing its values.
enum ProjectMilestoneAct { achieve, accept, reopen, archive, restore, remove }

/// One milestone of a project.
class ProjectMilestone {
  const ProjectMilestone({
    required this.id,
    required this.title,
    required this.weight,
    required this.state,
    required this.revision,
    this.due,
    this.amount,
    this.needsAcceptance = false,
    this.achievedOn,
    this.acceptedOn,
    this.acceptedBy,
    this.acceptedReference,
    this.archivedOn,
    this.line,
  });

  /// The longest title, name and reference, and the heaviest weight, as the server takes them.
  static const longestText = 180, heaviest = 1000;

  final String id, title;

  /// How much of the project it is, against the other weights.
  final int weight;
  final ProjectMilestoneState state;

  /// The state of the row a change of it is made on.
  final int revision;

  /// The day it is due, `yyyy-mm-dd`; null for none.
  final String? due;

  /// Its fixed price before VAT; null where its work is invoiced by the hour.
  final ExactDecimal? amount;

  /// Whether the customer accepts it before its price is invoiced.
  final bool needsAcceptance;

  /// The days it was achieved, accepted and archived, `yyyy-mm-dd`.
  final String? achievedOn, acceptedOn, archivedOn;

  /// Who accepted it, and under which reference, where that was written down.
  final String? acceptedBy, acceptedReference;

  /// Its line among the work; null while it has none.
  final ProjectMilestoneLine? line;

  bool get archived => archivedOn != null;

  /// Its work was done, whether or not the customer accepted it yet.
  bool get achieved => achievedOn != null;

  /// It counts in the percentage: an archived one only when it was achieved.
  bool get counts => !archived || achieved;

  /// Its line waits to be put on an invoice.
  bool get ready => line?.state == ProjectEntryState.ready;

  /// Its line is on a draft or an invoice, so that its price and its acceptance stand.
  bool get priceStands => switch (line?.state) {
    ProjectEntryState.inReview || ProjectEntryState.invoiced => true,
    _ => false,
  };
}

/// What [weight] is of the whole in percent, rounded down as the overview does, beside the [others] that count. [except]
/// is the milestone the weight belongs to, which is not counted twice.
int projectMilestoneShare(int weight, Iterable<ProjectMilestone> others, {String? except}) {
  final rest = others.where((m) => m.counts && m.id != except).fold(0, (sum, m) => sum + m.weight);
  return weight * 100 ~/ (rest + weight);
}

/// What is wrong with a typed value of a milestone.
enum ProjectMilestoneProblem { titleMissing, titleTooLong, weight, outsideProject, tooLong }

/// What is wrong with the [title] of a milestone; null when it may be sent.
ProjectMilestoneProblem? projectMilestoneTitleProblem(String title) => switch (title.trim().length) {
  0 => ProjectMilestoneProblem.titleMissing,
  > ProjectMilestone.longestText => ProjectMilestoneProblem.titleTooLong,
  _ => null,
};

/// The weight typed as [text]; null when it is no whole number the server takes.
int? projectMilestoneWeight(String text) => switch (int.tryParse(text.trim())) {
  final n? when n >= 1 && n <= ProjectMilestone.heaviest => n,
  _ => null,
};

/// Whether [day], `yyyy-mm-dd`, lies within the dates of [project].
bool projectHoldsDay(Project project, String day) =>
    day.compareTo(project.starts) >= 0 && (project.ends == null || day.compareTo(project.ends!) <= 0);

/// A milestone as a person typed it: a new one, or the change of the one read at [revision].
class ProjectMilestoneDraft {
  const ProjectMilestoneDraft({
    required this.id,
    required this.project,
    required this.title,
    required this.weight,
    required this.due,
    required this.amount,
    required this.needsAcceptance,
    this.revision,
  });

  final String id, project, title;
  final int weight;
  final String? due;

  /// The price before VAT as decimal text; null for none.
  final String? amount;
  final bool needsAcceptance;

  /// Null for a new one.
  final int? revision;
}
