// SPDX-License-Identifier: AGPL-3.0-or-later

/// Thrown by an action that stops because the person left what it was about:
/// the page is gone, or another business is shown. Nothing was sent, saved or
/// kept, and nothing is said: the person did it and has gone on.
///
/// The guards of the actions (`runGuarded`, `printOrRetry`) trace it and are
/// silent; the caller sees an action that was not done.
class ActionStopped implements Exception {
  const ActionStopped(this.why);

  /// For the trace.
  final String why;

  @override
  String toString() => 'ActionStopped: $why';
}
