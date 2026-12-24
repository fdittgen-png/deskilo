// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_recording/task_guide.dart';

/// What a person can ask of the guide that is open. The host's session answers
/// and says with its next state what came of it.
abstract interface class GuideCommands {
  /// Goes to the step [id].
  void visit(String id);

  /// The person read or did the current step, which nobody can observe.
  void acknowledge();

  /// Goes on without the current step.
  void skip();

  /// Goes to the step before.
  void back();

  /// Ends the guide before its last step.
  void stop();

  /// Goes on after a pause; false where the guide cannot.
  bool resume();

  /// Puts an ended guide away.
  void close();

  /// The person asked for the page of [step] and [page] is open now: that may
  /// be all the step waits for. No field and no command is done by it.
  void opened(GuideStep step, {required String page});
}
