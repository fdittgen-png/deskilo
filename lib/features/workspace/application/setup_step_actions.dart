// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide's own actions on a step. A step that holds the usual values
// is kept as it is, one the server cannot verify is marked done, and either is
// taken back; any other step has to be set up. The server applies the same
// rules (acknowledge_setup_step) and refuses what this would not offer.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/local_setup.dart';
import '../domain/setup_status.dart';
import '../providers/local_setup_providers.dart';

part 'setup_step_actions.g.dart';

/// What a step offers.
enum SetupStepOffer { keep, done, undo }

/// Does what a person answers to a step on the guide's own page.
class SetupStepActions {
  const SetupStepActions(this._repository);
  final LocalSetupRepository _repository;

  /// The one action [step] offers, or null. The status does not say whether a
  /// set step was set or only kept, so [kept] tells it.
  static SetupStepOffer? offerFor(SetupStepStatus step, {bool kept = false}) {
    if (step.settled) return step.manual || kept ? SetupStepOffer.undo : null;
    if (step.value == SetupStepValue.usual) return SetupStepOffer.keep;
    if (step.manual && step.state == SetupStepState.needsConfiguration) return SetupStepOffer.done;
    return null;
  }

  /// Does what [step] offers in [workspaceId]. Returns false, writing
  /// nothing, when it offers nothing; a server refusal propagates.
  Future<bool> run(String workspaceId, SetupStepStatus step, {bool kept = false}) async {
    switch (offerFor(step, kept: kept)) {
      case null:
        return false;
      case SetupStepOffer.undo:
        await _repository.clearStepAcknowledgement(workspaceId, step.step);
      case SetupStepOffer.keep || SetupStepOffer.done:
        await _repository.acknowledgeStep(workspaceId, step.step);
    }
    return true;
  }
}

/// The guide's Keep, Mark as done and Undo.
@riverpod
SetupStepActions setupStepActions(Ref ref) =>
    SetupStepActions(ref.watch(localSetupRepositoryProvider));
