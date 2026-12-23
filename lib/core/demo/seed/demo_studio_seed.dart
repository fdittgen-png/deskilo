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
  'sessionAppointments': true, // #5348: the desk's appointments, handed over
  'sessionRequests': true, // Advanced inversions is joined on request
  'sessionRoomReservations': true, // Emil and Dalia reserve its rooms
  'standaloneInvoicing': true, // what room hire is invoiced with
  'sessionRoomHire': true, // Emil pays for the rooms he uses for his own clients
});

/// Ada owns the studio, and one regular comes to its classes; #3642 brings Bruno in as a customer. #4352: Dalia, who
/// teaches here, is a member too, the employee her engagement names; and so is Emil, who reserves a room for himself; and
/// Priya, who is in the breathwork course.
void seedStudioPeople(FakeWorkspaceRepository space) => seedDemoBusinessPeople(
  space,
  demoStudioSpaceId,
  DemoPersona.owner.person,
  const [('brighton-customer-hughes', 'Ellie Hughes'), (demoStudioDaliaMemberId, 'Dalia Okafor'),
    (demoStudioEmilMemberId, 'Emil Brandt'), ('brighton-customer-shah', 'Priya Shah')],
);
