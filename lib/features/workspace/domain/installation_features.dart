// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- the personal shell is the installation's decision (since #4758 the Me functions are not: each person hides
// what they do not use, in their own profile settings); its flag is the installation's decision, not a business's: the installation
// serves them (installation_features_v1, 1135) and its platform owner switches them. One reader for every such flag:
// what the installation says, or the registry's built-in default while it has not said it (loading, offline, or a
// server before 1135).
import 'workspace_feature.dart';

/// The flags decided for the whole installation (installation_feature_keys() on the server says the same).
const installationFeatures = {
  WorkspaceFeature.personalShell,
  WorkspaceFeature.availabilitySearch,
};

/// Whether [feature] is on: the installation's answer [served] when it gave one, the built-in default otherwise.
bool installationFeatureOn(
  Map<String, bool>? served,
  WorkspaceFeature feature,
) =>
    served?[feature.dbKey] ??
    effectiveFeatures(resolveEnabledFeatures(platformFeaturesOnByDefault))
        .contains(feature);

/// Reads and switches the installation's own flags.
abstract interface class InstallationFeaturesRepository {
  /// Each installation flag by its key, on or off.
  Future<Map<String, bool>> read();

  /// The platform owner switches [feature]; answers the flags as they now stand.
  Future<Map<String, bool>> set(WorkspaceFeature feature, {required bool on});
}
