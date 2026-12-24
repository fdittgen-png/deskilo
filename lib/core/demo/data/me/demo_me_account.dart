// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's personal account: one in-memory account of Me, whose businesses and accesses are read from what the Demo
// already holds, and which also answers for leaving a space.
import '../../demo_fixture.dart';
import '../../demo_space_routing.dart' show kDemoInstallationId;
import '../me_repository.dart';
import 'demo_business_capacities.dart';

/// The persona's personal home at the fictional installation: its chosen spaces are named by network reference.
FakeMeRepository demoMe(DemoFixture fixture) {
  final me = FakeMeRepository(
    homeInstallationId: kDemoInstallationId,
    // The one list holds every space's row.
    spaceLabels: {for (final w in fixture.workspaces.workspaces) w.id: w.name},
  );
  // Whoever is looked through leaves for themself: the next person is still a member.
  final left = <(String person, String business)>{};
  return me
    ..onLeave = ((business) => left.add((fixture.profiles.myUserId, business)))
    ..knowingBusinesses = (() => demoKnowingBusinesses(
      fixture,
      left: {
        for (final (person, business) in left)
          if (person == fixture.profiles.myUserId) business,
      },
    ))
    ..billingSources = (() => demoBillingSources(fixture));
}

/// Leaving a space goes to the persona's own account [me], so the list of businesses follows it.
FakeMeRepository demoAccessOf(Object me) => me is FakeMeRepository ? me : FakeMeRepository();
