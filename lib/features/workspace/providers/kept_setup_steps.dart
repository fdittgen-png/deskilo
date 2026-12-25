// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The usual values a person said yes to since the app was opened. The server's
// status calls a kept step set, like one somebody filled in, so only this tells
// the guide where Undo has something to take back.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The steps kept in this session, each as its business and its id.
class KeptSetupSteps extends Notifier<Set<(String workspaceId, String step)>> {
  @override
  Set<(String, String)> build() => const {};

  /// Notes that [step] of the business [workspaceId] was kept, or taken back.
  void mark(String workspaceId, String step, {required bool kept}) => state = {
    for (final k in state)
      if (k != (workspaceId, step)) k,
    if (kept) (workspaceId, step),
  };
}

/// The steps kept in this session.
final keptSetupStepsProvider = NotifierProvider<KeptSetupSteps, Set<(String, String)>>(KeptSetupSteps.new);
