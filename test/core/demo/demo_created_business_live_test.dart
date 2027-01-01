// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's sample data is the business it opens with. A business the visitor creates there holds none: the people and
// bookings of another one do not keep it from going live, and nobody is told that it was filled when it was not.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/workspace/domain/go_live_way.dart';
import 'package:deskilo/features/workspace/domain/new_workspace.dart';
import 'package:deskilo/features/workspace/providers/go_live_providers.dart';
import 'package:deskilo/features/workspace/providers/sample_data_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/device_answers.dart';

void main() {
  setUp(answerForTheDevice);
  tearDown(noDeviceAnswers);

  test('a business made in the Demo holds no sample data and can go live', () async {
    final demo = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(demo.dispose);
    final made = await demo
        .read(workspaceRepositoryProvider)
        .createWorkspace(
          const NewWorkspace(
            name: 'Corner shop',
            countryCode: 'FR',
            currencyCode: 'EUR',
            timezone: 'Europe/Paris',
            requestId: 'made-1',
          ),
        );
    demo.invalidate(myWorkspacesProvider);
    await demo.read(activeWorkspaceIdProvider.notifier).select(made);
    final way = demo.listen(goLiveWayProvider, (_, _) {});
    for (var i = 0; i < 50 && way.read() == null; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect((await demo.read(currentWorkspaceProvider.future))?.id, made);
    expect(way.read(), isA<DeclaredReal>());

    final samples = demo.read(sampleDataRepositoryProvider);
    expect(await samples.status(made), isNull);
    await expectLater(samples.fill(made, 'fill-1'), throwsStateError);
    expect(await samples.status(made), isNull);
    // the business the Demo opens with is what it always was
    expect((await samples.status(demoFirstSpaceId))?.members, greaterThan(0));
  });
}
