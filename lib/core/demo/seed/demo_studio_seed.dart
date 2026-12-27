// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- Studio Brighton, the Demo's studio without places (#3644's second Demo business): a yoga and pilates
// studio in Brighton (Great Britain, pounds, Europe/London), owned by Ada, of the kind `studio`. This is its shell: the
// business and its people. Its two classes are in demo_money.dart, its closure day in demo_space_seed.dart and its
// timetable in demo_session_seed.dart. #3642 (S13) extends this business -- its bookings, passes, appointments and
// history -- over the same id, [demoStudioSpaceId].
import '../data/business_kind_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_business_shell.dart';
import 'demo_session_seed.dart' show demoStudioDaliaMemberId, demoStudioEmilMemberId, demoStudioZone;
import 'demo_studio_history_seed.dart' show demoStudioCustomers;

/// The business as its owner set it up: British, in pounds, on London's clock, configured through its kind (#3641: the
/// studio's profile, its sessions and passes), with its appointments and its classes on request on.
DemoBusinessRow demoStudioSpace() => demoBusinessRow((
  id: demoStudioSpaceId,
  name: 'Studio Brighton',
  country: 'GB',
  currency: 'GBP',
  timezone: demoStudioZone,
  invite: 'BRIGHTON2026',
  address: (street: '12 Kensington Gardens', postalCode: 'BN1 4AL', city: 'Brighton'),
  branding: const {
    'seed_color': '#7C3AED',
    'pattern': 'waves',
    'symbol_text': 'B',
    'symbol_color': '#7C3AED',
  },
  registered: null,
), {
  ...demoKindProfile('studio'),
  'sessionRoomHire': true, // Emil pays for the rooms he uses for his own clients
  'purchases': true, // what the studio owes, his fees among it
  'sessionFreelanceFees': true, // Emil, Dalia and Priya work under contracts of their own
  'employees': true, // Dalia is employed, since before anybody stated the terms
  'memberAbsences': true, // Dalia has a morning off
  'decisionSurface': true, // What needs you: her requests, and the sessions nobody gives while she is away
});

/// Ada owns the studio. Its customers are those of the years behind it seen on [today] (demo_studio_history_seed.dart),
/// whoever left among them as somebody who left; Ellie Hughes is its regular, and Priya Shah is in the breathwork course.
/// Dalia, who teaches here, is a member too, the employee her engagement names; and so is Emil, who reserves a room for
/// himself.
void seedStudioPeople(FakeWorkspaceRepository space, DateTime today) {
  final customers = demoStudioCustomers(today);
  seedDemoBusinessPeople(
    space,
    demoStudioSpaceId,
    DemoPersona.owner.person,
    [
      for (final c in customers) (c.id, c.name),
      (demoStudioDaliaMemberId, 'Dalia Okafor'),
      (demoStudioEmilMemberId, 'Emil Brandt'),
    ],
    dates: {for (final c in customers) c.id: (joined: c.joined, left: c.left)},
  );
}
