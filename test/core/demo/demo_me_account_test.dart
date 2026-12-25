// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's personal home follows what the visitor does: a place that was left is one of the past, everybody has the name
// their profile bears, and the person's classes are there whatever page of the business was open before.
import 'package:deskilo/core/demo/data/me/demo_me_account.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId, demoSecondSpaceId;
import 'package:deskilo/core/demo/demo_space_routing.dart' show kDemoInstallationId;
import 'package:deskilo/features/auth/providers/auth_providers.dart' show authRepositoryProvider;
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/domain/visibility.dart' show PreviewAudience;
import 'package:deskilo/features/me/providers/me_providers.dart' show meRepositoryProvider;
import 'package:deskilo/features/me/providers/public_profile_providers.dart' show publicPersonProvider;
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionBookingPortProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a place that was left stands among the past ones, and the others stay', () async {
    final fixture = DemoFixture.build(), me = demoMe(fixture);
    Future<Map<String, RefStatus?>> places() async => {
      for (final ref in (await me.myWorkspaceRefs()).refs) ref.networkId.split(':').last: ref.status,
    };
    final before = await places();
    expect(before[demoSecondSpaceId], RefStatus.active);
    await me.leaveSpace(demoSecondSpaceId);
    expect(await places(), {...before, demoSecondSpaceId: RefStatus.exited});
  });

  test('a public profile stays public once its owner has signed out and no page of Me is open', () async {
    final fixture = DemoFixture.build(), owner = fixture.profiles.myUserId;
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    await container.read(meRepositoryProvider).setPublicProfile(publish: true);
    await container.pump();
    await container.read(authRepositoryProvider).signOut();
    expect((await container.read(publicPersonProvider(owner).future))?.name, isNotEmpty);
    expect(await container.read(publicPersonProvider('user-2').future), isNull, reason: 'only who published');
  });

  test('how others see me says the name of my profile', () async {
    final fixture = DemoFixture.build();
    final mine = fixture.profiles.profiles.singleWhere((p) => p.id == fixture.profiles.myUserId);
    final seen = await demoMe(fixture).previewMyAccount(PreviewAudience.mySpaces);
    expect(seen.name, mine.displayName);
  });

  test('my classes are still read once a page of classes of the business is closed again', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    const source = MyReservationsSource(installationId: kDemoInstallationId, workspaceIds: [demoFirstSpaceId], hostedHere: true);
    final query = MyReservationsQuery(
      from: fixture.seededAt.subtract(const Duration(days: 30)),
      to: fixture.seededAt.add(const Duration(days: 60)),
    );
    Future<List<String>> mine() async =>
        [for (final c in (await container.read(mySessionsRepositoryProvider).page(source, query)).items) c.id];

    final before = await mine();
    expect(before, isNotEmpty);
    container.listen(sessionBookingPortProvider, (_, _) {}).close();
    await container.pump();
    expect(await mine(), before);
  });
}
