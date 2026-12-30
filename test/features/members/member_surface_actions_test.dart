// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is offered which action for a member, on the sheet of the members' list and on the member's page, written down for
// every viewer against every state of a member, with every switch on, with every switch off and with each one off alone.
// A line reads: the action | the viewers | the members they are offered it for.
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/member_surfaces.dart';

/// The sheet with every switch on.
const _sheetOn = [
  'approveJoin | owner coOwner admin adminWithoutRights | pending',
  'rejectJoin | owner coOwner admin adminWithoutRights | pending',
  'agreement | owner coOwner admin viewFinances | active managed owner coOwner appointed self',
  'agreement | adminWithoutRights manageMembers manageReservations manageServices operateKiosk manageRoles member | self',
  'message | everybody | active owner coOwner appointed',
  'service | owner coOwner admin adminWithoutRights manageServices | active managed owner coOwner appointed self',
  'service | manageMembers manageReservations operateKiosk manageRoles viewFinances member | self',
  'subscription | owner coOwner admin manageMembers | pending active paused exited managed owner coOwner appointed self',
  'overage | owner coOwner | active managed owner coOwner appointed self',
  'reservationLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'simultaneousLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'levelPermission | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'badges | owner | active managed coOwner appointed',
  'badges | coOwner admin operateKiosk | active managed coOwner appointed self',
  'addRole | owner coOwner manageRoles | active managed owner coOwner appointed',
  'coOwnerAppoint | owner coOwner | active managed coOwner appointed',
  'coOwnerActivate | owner | coOwner appointed',
  'coOwnerActivate | coOwner | coOwner appointed self selfKiosk',
  'kioskToggle | owner coOwner admin operateKiosk | active kiosk managed',
  'kioskSelfRevert | everybody | selfKiosk',
  'pauseOrReactivate | owner | pending active paused kiosk managed coOwner appointed',
  'pauseOrReactivate | coOwner | pending active paused kiosk managed coOwner appointed self selfKiosk',
  'pauseOrReactivate | admin manageMembers | active paused kiosk managed coOwner appointed self selfKiosk',
  'negotiation | owner coOwner admin | active managed owner coOwner appointed',
  'employment | owner coOwner | pending active paused exited kiosk managed owner coOwner appointed self selfKiosk',
  'employment | admin adminWithoutRights manageMembers manageReservations manageServices operateKiosk manageRoles viewFinances member | self selfKiosk',
];

/// The sheet with every switch off.
const _sheetOff = [
  'approveJoin | owner coOwner admin adminWithoutRights | pending',
  'rejectJoin | owner coOwner admin adminWithoutRights | pending',
  'subscription | owner coOwner admin manageMembers | pending active paused exited managed owner coOwner appointed self',
  'overage | owner coOwner | active managed owner coOwner appointed self',
  'reservationLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'simultaneousLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'badges | owner | active managed coOwner appointed',
  'badges | coOwner admin operateKiosk | active managed coOwner appointed self',
  'makeAdminOrMember | owner | active managed coOwner appointed',
  'makeAdminOrMember | coOwner | active managed coOwner appointed self',
  'kioskToggle | owner coOwner admin operateKiosk | kiosk',
  'kioskSelfRevert | everybody | selfKiosk',
  'pauseOrReactivate | owner | pending active paused kiosk managed coOwner appointed',
  'pauseOrReactivate | coOwner | pending active paused kiosk managed coOwner appointed self selfKiosk',
  'pauseOrReactivate | admin manageMembers | active paused kiosk managed coOwner appointed self selfKiosk',
  'employment | owner coOwner | pending active paused exited kiosk managed owner coOwner appointed self selfKiosk',
  'employment | admin adminWithoutRights manageMembers manageReservations manageServices operateKiosk manageRoles viewFinances member | self selfKiosk',
];

/// The page with every switch on.
const _pageOn = [
  'approveJoin | owner coOwner admin adminWithoutRights | pending',
  'rejectJoin | owner coOwner admin adminWithoutRights | pending',
  'agreement | owner coOwner admin viewFinances | active managed owner coOwner appointed self',
  'agreement | adminWithoutRights | self',
  'message | everybody | active owner coOwner appointed',
  'service | owner coOwner admin adminWithoutRights manageServices | active managed owner coOwner appointed self',
  'subscription | owner coOwner admin manageMembers | pending active paused exited managed owner coOwner appointed self',
  'overage | owner coOwner | active managed owner coOwner appointed self',
  'reservationLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'simultaneousLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'levelPermission | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'badges | owner | active managed coOwner appointed',
  'badges | coOwner admin operateKiosk | active managed coOwner appointed self',
  'addRole | owner coOwner manageRoles | active managed owner coOwner appointed',
  'coOwnerAppoint | owner coOwner | active managed coOwner appointed',
  'coOwnerActivate | owner | coOwner appointed',
  'coOwnerActivate | coOwner | coOwner appointed self selfKiosk',
  'kioskToggle | owner coOwner | active kiosk managed',
  'kioskToggle | admin operateKiosk | active kiosk managed self selfKiosk',
  'kioskSelfRevert | everybody | selfKiosk',
  'pauseOrReactivate | owner | pending active paused kiosk managed coOwner appointed',
  'pauseOrReactivate | coOwner | pending active paused kiosk managed coOwner appointed self selfKiosk',
  'pauseOrReactivate | admin manageMembers | active paused kiosk managed coOwner appointed self selfKiosk',
  'negotiation | owner coOwner admin | active managed owner coOwner appointed',
  'handOver | owner coOwner admin adminWithoutRights | managed',
  'email | owner coOwner admin adminWithoutRights | pending active paused exited kiosk managed owner coOwner appointed',
  'homeSite | owner coOwner admin adminWithoutRights | active managed owner coOwner appointed',
  'customerCapacity | owner coOwner | active managed owner coOwner appointed',
];

/// The page with every switch off.
const _pageOff = [
  'approveJoin | owner coOwner admin adminWithoutRights | pending',
  'rejectJoin | owner coOwner admin adminWithoutRights | pending',
  'subscription | owner coOwner admin manageMembers | pending active paused exited managed owner coOwner appointed self',
  'overage | owner coOwner | active managed owner coOwner appointed self',
  'reservationLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'simultaneousLimit | owner coOwner admin adminWithoutRights manageReservations | active managed owner coOwner appointed',
  'badges | owner | active managed coOwner appointed',
  'badges | coOwner admin operateKiosk | active managed coOwner appointed self',
  'makeAdminOrMember | owner | active managed coOwner appointed',
  'makeAdminOrMember | coOwner | active managed coOwner appointed self',
  'kioskToggle | owner coOwner | kiosk',
  'kioskToggle | admin operateKiosk | kiosk selfKiosk',
  'kioskSelfRevert | everybody | selfKiosk',
  'pauseOrReactivate | owner | pending active paused kiosk managed coOwner appointed',
  'pauseOrReactivate | coOwner | pending active paused kiosk managed coOwner appointed self selfKiosk',
  'pauseOrReactivate | admin manageMembers | active paused kiosk managed coOwner appointed self selfKiosk',
  'handOver | owner coOwner admin adminWithoutRights | managed',
  'email | owner coOwner admin adminWithoutRights | pending active paused exited kiosk managed owner coOwner appointed',
  'homeSite | owner coOwner admin adminWithoutRights | active managed owner coOwner appointed',
  'customerCapacity | owner coOwner | active managed owner coOwner appointed',
];

/// What the owner loses and gains for an active member when one switch alone is off, the same on both surfaces.
const _eachSwitch = [
  'memberReports | -agreement | +',
  'memberNotifications | -message | +',
  'services | -service | +',
  'levelBooking | -levelPermission | +',
  'kioskMode | -kioskToggle | +',
  'coOwner | -coOwnerAppoint | +',
  'roleAssignment | -addRole | +makeAdminOrMember',
  'priceNegotiations | -negotiation | +',
  // the badges somebody has are still shown and taken back
  'qrBadges | - | +',
];

/// The actions the two surfaces do not offer alike, and why.
const _meant = {
  'agreement': 'the page is one\'s own profile too: one\'s own agreement stands in Money and is not repeated there',
  'service': 'the page is one\'s own profile too: one\'s own services are recorded in Money',
  'kioskToggle': 'the sheet does not offer to make one\'s own account a terminal; the page does',
  'employment': 'a row on the sheet, a section of its own on the page',
  'handOver': 'only the page shows the identity of a managed member that is handed over',
  'email': 'only the page shows how a member is reached',
  'homeSite': 'only the page shows what a member\'s documents carry',
  'customerCapacity': 'only the page shows what a member\'s documents carry',
};

void main() {
  for (final (surface, on, off) in [
    (SurfaceOf.sheet, _sheetOn, _sheetOff),
    (SurfaceOf.page, _pageOn, _pageOff),
  ]) {
    group('the ${surface.name} offers', () {
      testWidgets('with every switch on', (tester) async {
        expect(await surfaceTable(tester, surface), on);
      });

      testWidgets('with every switch off', (tester) async {
        expect(await surfaceTable(tester, surface, off: {...surfaceSwitches}), off);
      });

      testWidgets('with one switch off, all but what that switch decides', (tester) async {
        expect(await switchTable(tester, surface, SurfaceViewer.owner, SurfaceSubject.active), _eachSwitch);
      });
    });
  }

  test('the surfaces differ only where it is meant', () {
    String actionOf(String line) => line.split(' | ').first;
    final onSheet = _sheetOn.toSet().difference(_pageOn.toSet()).map(actionOf).toSet();
    final onPage = _pageOn.toSet().difference(_sheetOn.toSet()).map(actionOf).toSet();
    expect({...onSheet, ...onPage}, _meant.keys.toSet());
    // the shared actions among them differ on the viewer's own record alone
    for (final line in [..._sheetOn, ..._pageOn].where((l) => const {'agreement', 'service'}.contains(actionOf(l)))) {
      if (!_sheetOn.contains(line) || !_pageOn.contains(line)) expect(line, endsWith('| self'));
    }
  });
}
