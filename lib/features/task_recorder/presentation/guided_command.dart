// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/observe/task_observer.dart';
import '../application/recorder_controller.dart';

/// A guarded command a guide saw: the attempt it was told, and the
/// recording's own token when one was live.
class GuidedCommand {
  const GuidedCommand(this.told, this.token);

  /// Takes the result for the guide; null when it waits for none.
  final TaskAttempt? told;
  final OperationToken? token;
}
