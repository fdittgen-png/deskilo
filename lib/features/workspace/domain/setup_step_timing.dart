// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How long a setup step takes, as the app tells the instance. A session is
// the time from opening a step's page to the step turning ready. The server
// keeps each one without a person — no user, no name, the workspace only as
// the key that makes a repeat harmless. Nothing leaves the instance. This app
// shows no times and asks for none; older apps still read them.

/// One finished session on a step, as the app reports it.
class SetupStepObservation {
  const SetupStepObservation({
    required this.workspaceId,
    required this.step,
    required this.openedAt,
    required this.duration,
  });

  final String workspaceId;
  final String step;

  /// When the step's page was opened; with the workspace and the step,
  /// what makes reporting the same session twice harmless.
  final DateTime openedAt;

  /// From [openedAt] to the step turning ready.
  final Duration duration;
}
