// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says who chose three switches of its main business, each set on another way, and by the rule of the server
// says nothing of one the visitor changed since.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/workspace/domain/feature_choice.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('three switches of the Demo, each set on another way, until the visitor changes one', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);

    final choices = await container.read(featureChoicesReaderProvider).choices(demoFirstSpaceId);
    expect(choices.map((feature, choice) => MapEntry(feature, (choice.source, choice.on))), {
      WorkspaceFeature.placeBooking: (FeatureChoiceSource.setup, true),
      WorkspaceFeature.sessions: (FeatureChoiceSource.savedConfiguration, true),
      WorkspaceFeature.recordingPrivacy: (FeatureChoiceSource.byHand, false),
    });
    expect(choices[WorkspaceFeature.sessions]!.version, '2');
    expect(choices[WorkspaceFeature.recordingPrivacy]!.by, isNotEmpty);

    await container.read(workspaceRepositoryProvider).setFeatureFlags(demoFirstSpaceId, {'recordingPrivacy': true});
    container.invalidate(myWorkspacesProvider);
    final after = await container.read(featureChoicesReaderProvider).choices(demoFirstSpaceId);
    expect(after.keys, {WorkspaceFeature.placeBooking, WorkspaceFeature.sessions});
  });
}
