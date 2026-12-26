// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a request about a member's time on a project asks for, read from its record.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The time a member recorded and that waits for a decision, or was decided.
class ProjectTimeRequest {
  const ProjectTimeRequest({required this.project, required this.day, required this.minutes, required this.words});

  /// Reads the payload of a project_time event; what is missing is empty, so the line still says the rest.
  factory ProjectTimeRequest.fromJson(Map<String, Object?> json) {
    final r = JsonReader.of(json, context: 'project time request');
    return ProjectTimeRequest(
      project: r.stringOr('project'),
      day: r.stringOr('day'),
      minutes: r.intOrNull('minutes') ?? 0,
      words: r.stringOr('description'),
    );
  }

  /// The title of the project.
  final String project;

  /// The day of the work, as YYYY-MM-DD.
  final String day;
  final int minutes;

  /// What the member did.
  final String words;
}
