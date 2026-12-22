// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What whoever manages the services does to a session waiting for its engagement: chooses one. The server decides; what it
// refused is told as a room's or a practitioner's change is (changed since it was read, or anything else in the server's
// own words).
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/guarded.dart';
import '../domain/session_engagement_choice.dart';
import 'session_refused.dart';
import 'session_resource_commands.dart' show SessionResourceProblem;

class SessionEngagementCommands {
  const SessionEngagementCommands(this._port);

  final SessionEngagementPort _port;

  /// Gives the waiting session [session] the engagement [engagementId], over the revision it was read at.
  Future<SessionRefused<SessionResourceProblem>?> choose(
    String workspaceId,
    SessionEngagementWaiting session,
    String engagementId,
  ) async {
    Object? refused;
    final problem = await guardSave(
      domain: 'sessions',
      message: 'choose session engagement failed',
      action: () => _port.choose(
        workspaceId,
        session.sessionId,
        engagementId,
        expectedRevision: session.revision,
      ),
      problem: (e) {
        refused = e;
        return serverErrorCode(e) == DkCode.dko05
            ? SessionResourceProblem.changed.name
            : SessionResourceProblem.failed.name;
      },
    );
    return problem == null
        ? null
        : SessionRefused(
            SessionResourceProblem.values.byName(problem),
            refused,
          );
  }
}
