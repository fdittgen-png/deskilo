// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// A request is an account record, even when workspace admission was refused.
typedef ApplicationCursor = ({DateTime at, String id});

class WorkspaceApplication {
  const WorkspaceApplication({
    required this.id,
    required this.workspaceName,
    required this.applicantName,
    required this.status,
    required this.createdAt,
    required this.isApplicant,
  });
  final String id, workspaceName, applicantName, status;
  final DateTime createdAt;
  final bool isApplicant;
  ApplicationCursor get cursor => (at: createdAt, id: id);

  /// How the request was decided; null while it is open (or a status this
  /// build does not know).
  ApplicationOutcome? get outcome =>
      ApplicationOutcome.values.asNameMap()[status];

  factory WorkspaceApplication.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'workspace_application');
    return WorkspaceApplication(
      id: r.string('id'),
      workspaceName: r.string('workspace_name'),
      applicantName: r.stringOr('applicant_name'),
      status: r.string('status'),
      createdAt: r.dateTime('created_at'),
      isApplicant: r.boolOr('is_applicant', fallback: false),
    );
  }
}

class ApplicationMessage {
  const ApplicationMessage({
    required this.id,
    required this.authorName,
    required this.kind,
    required this.body,
    required this.createdAt,
    required this.isMine,
  });
  final String id, authorName, kind, body;
  final DateTime createdAt;
  final bool isMine;
  ApplicationCursor get cursor => (at: createdAt, id: id);

  /// The kind as a named value; null: one this build does not know.
  ApplicationMessageKind? get knownKind =>
      ApplicationMessageKind.values.asNameMap()[kind];

  factory ApplicationMessage.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'application_message');
    return ApplicationMessage(
      id: r.string('id'),
      authorName: r.stringOr('author_name'),
      kind: r.string('kind'),
      body: r.string('body'),
      createdAt: r.dateTime('created_at'),
      isMine: r.boolOr('is_mine', fallback: false),
    );
  }
}

abstract interface class WorkspaceApplicationRepository {
  Future<List<WorkspaceApplication>> list({ApplicationCursor? before});
  Future<List<ApplicationMessage>> thread(
    String id, {
    ApplicationCursor? before,
  });
  Future<void> send(String id, String body, {required String expectedAccount});
}

/// #4418 -- how an admission request was decided.
enum ApplicationOutcome { confirmed, rejected }

/// #4418 -- what a message on an admission request says (0303).
enum ApplicationMessageKind { discussion, accepted, refused }
