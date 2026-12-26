// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who chose the switches of the Demo's main business: three functions, each set on another way, so that the detail on
// Features has a line to show for each. Everything else the business has was switched on before such a record was kept,
// as in a real business of some age.
import '../../../features/workspace/domain/feature_choice.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../dataset/demo_cast.dart';
import '../demo_space_ids.dart';

/// The functions of the main business with a record, as seen on the day [now]: the setup brought the booking of places,
/// a saved configuration the classes, and the owner switched the privacy of recordings off by hand.
Map<WorkspaceFeature, FeatureChoice> demoFeatureChoices(DateTime now) => {
  WorkspaceFeature.placeBooking: FeatureChoice(
    on: true,
    at: now.subtract(const Duration(days: 60)),
    source: FeatureChoiceSource.setup,
  ),
  WorkspaceFeature.sessions: FeatureChoice(
    on: true,
    at: now.subtract(const Duration(days: 30)),
    source: FeatureChoiceSource.savedConfiguration,
    name: 'Studio de yoga',
    version: '2',
  ),
  WorkspaceFeature.recordingPrivacy: FeatureChoice(
    on: false,
    at: now.subtract(const Duration(days: 5)),
    source: FeatureChoiceSource.byHand,
    by: demoCast.first.name,
  ),
};

/// Answers who chose the switches of a business of the Demo, by the rules of the server.
class DemoFeatureChoices implements FeatureChoicesReader {
  /// Reads the switches as they stand now with [_enabled]; the seed is told from [_now].
  const DemoFeatureChoices(this._enabled, this._now);

  final Future<Set<WorkspaceFeature>> Function(String workspaceId) _enabled;
  final DateTime _now;

  @override
  Future<Map<WorkspaceFeature, FeatureChoice>> choices(String workspaceId) async {
    if (workspaceId != demoFirstSpaceId) return const {};
    final on = await _enabled(workspaceId);
    // a switch the visitor changed since is no longer what the seed says of it
    return demoFeatureChoices(_now)..removeWhere((feature, choice) => on.contains(feature) != choice.on);
  }
}
