// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the editor of a project or an entry is opened with.
import '../../../core/ids/request_id.dart';
import '../domain/project.dart';

/// What the editor works on: the book it adds to and the project open on
/// the page (null on the list).
class ProjectEditorScope {
  const ProjectEditorScope({required this.book, this.active});

  final ProjectBook book;
  final String? active;
}

/// One editor of [kind] in [workspaceId] opening on [day]; with [event], the
/// time that scheduled event becomes; with [project], the change of that
/// project.
class ProjectEditorRequest {
  ProjectEditorRequest({
    required this.workspaceId,
    required this.kind,
    required this.day,
    required this.scope,
    this.event,
    this.project,
  }) : id = project?.id ?? event?.id ?? newRequestId();

  final String workspaceId;
  final ProjectKind kind;
  final DateTime day;
  final ProjectEditorScope scope;
  final ProjectEntry? event;

  /// The project changed; null for a new record.
  final Project? project;

  /// The id the record is filed under: the event's when converting it, the
  /// project's when changing it.
  final String id;
}
