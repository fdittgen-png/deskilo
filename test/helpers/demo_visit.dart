// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A visit to the Demo without its pages: the real session and, one after the other, the container of each person the
// visitor looks as. What a test finds after "View as" is what the next person finds.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'demo_journey.dart';

/// The Demo as one visitor walks it: one session, and one container at a time for the person they look through,
/// made as the Demo makes it. For tests that read the ports and need no page.
class DemoVisit {
  DemoVisit() : _journey = DemoJourney.start() {
    TestWidgetsFlutterBinding.ensureInitialized(); // the settings are read from the app's own assets
    addTearDown(() {
      _container?.dispose();
      _journey.dispose();
    });
  }

  final DemoJourney _journey;
  ProviderContainer? _container;

  /// The records of the session as it stands.
  DemoFixture get fixture => _journey.fixture;

  /// Looks as [persona]: the container before is gone and a new one stands over the same session, as "View as" does.
  /// [more] overrides what only this look needs, such as the rights of a person the Demo does not have.
  Future<ProviderContainer> lookAs(DemoPersona persona, {List<Override> more = const []}) {
    _journey.root.read(demoSessionControllerProvider.notifier).viewAs(persona);
    return _open(more);
  }

  /// Goes to the business [id] in the look that is open, as the switch at the top of the app does. The studio stands in the
  /// list once somebody follows the link to it, so going there follows it.
  Future<void> openSpace(String id) async {
    if (id == demoStudioSpaceId) {
      _journey.fixture.revealStudio();
      _container!.invalidate(myWorkspacesProvider);
    }
    final look = _container!..listen(enabledFeaturesSyncProvider, (_, _) {});
    await look.read(activeWorkspaceIdProvider.notifier).select(id);
    await look.read(currentWorkspaceProvider.future);
    await look.read(myMemberProvider.future);
    await look.read(currentSettingsProvider.future);
  }

  /// Starts the Demo over: a new session with data of its own.
  Future<ProviderContainer> startOver() {
    _journey.root.read(demoSessionControllerProvider.notifier).reset();
    return _open();
  }

  /// A container over the session as it stands and [more], with its business, its person and its settings known.
  Future<ProviderContainer> _open([List<Override> more = const []]) async {
    _container?.dispose();
    final container = _container = ProviderContainer(overrides: [...demoOverrides(_journey.fixture), ...more])
      // the app's pages keep these alive; a reader without a listener would wait for a paused provider
      ..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    container
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(currentSettingsProvider, (_, _) {});
    await container.read(myMemberProvider.future);
    await container.read(currentSettingsProvider.future);
    return container;
  }
}
