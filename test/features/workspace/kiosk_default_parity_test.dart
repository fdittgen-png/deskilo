// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The terminal of a business that never chose it, in the app as on the server. The server resolves an unchosen flag
// with feature_raw: on only when its registry row is on by default AND core. The app resolves it from the manifest,
// and its fallbacks (no workspace yet, the Demo fake, server choice) read the manifest's default. A new business
// without places and without a kioskMode key has its terminal off in every one of them.
import 'package:deskilo/features/workspace/domain/feature_registry_sql.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lint/lint_sources.dart';

void main() {
  test('a new business without places has its terminal off, in the app as on the server', () {
    final registry = accumulatedFeatureRegistry([for (final f in sqlFiles('supabase/migrations')) f.readAsStringSync()]);
    final row = registry[WorkspaceFeature.kioskMode.dbKey]!;
    // feature_raw (0437): an unchosen flag is on only when its row is on by default and core
    final serverOn = row['default'] == true && row['core'] == true;
    expect(serverOn, isFalse);

    const flags = {'placeBooking': false};
    expect(resolveEnabledFeatures(flags).contains(WorkspaceFeature.kioskMode), serverOn);
    expect(featureManifest[WorkspaceFeature.kioskMode]!.defaultOn, row['default']);
    expect(platformFeaturesOnByDefault, isNot(contains(WorkspaceFeature.kioskMode.dbKey)));
    expect(
      effectiveFeatures(resolveEnabledFeatures(platformFeaturesOnByDefault)),
      isNot(contains(WorkspaceFeature.kioskMode)),
    );
    expect(defaultFeatureFlagsForNewWorkspace()[WorkspaceFeature.kioskMode.dbKey], isFalse);
  });

  test('a terminal chosen on stays on whatever places say: the default decides only an unchosen one', () {
    final on = resolveEnabledFeatures(const {'placeBooking': false, 'kioskMode': true});
    expect(on, contains(WorkspaceFeature.kioskMode));
  });
}
