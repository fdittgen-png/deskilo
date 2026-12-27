// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How far a milestone is, and one on its day as the calendar, the schedule and the overview name it.

/// How far a milestone is, by the server's word.
enum ProjectMilestoneState {
  planned,
  achieved,

  /// Achieved, and the customer has still to accept it.
  awaiting,
  accepted,
  archived,

  /// A word this app does not know.
  unknown;

  /// The state the server calls [wire].
  static ProjectMilestoneState of(String? wire) => values.asNameMap()[wire] ?? unknown;
}

/// The next milestone of a project, as its overview names it.
typedef ProjectNextMilestone = ({String id, String title, String? due});

/// A milestone on its day, as the calendar and the schedule show it. Its project is null where only one is shown.
typedef ProjectMilestoneDay = ({String id, String? project, String title, String? due, ProjectMilestoneState state});
