// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wall tablet at the door: a studio with places off gets the door check-in as the tablet's screen, a badge checks
// its holder in and the tablet greets them, the refusals are said by name (unknown badge, nothing open, a tablet no
// longer allowed), and a lost answer is recovered by presenting the badge again. A business with places keeps its
// plan; with sessions as well, the door opens over it and closes back to it. Phone and tablet widths.
import 'package:deskilo/features/kiosk/presentation/screens/kiosk_screen.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_door.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_door.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_door_screen.dart';
import 'package:deskilo/features/sessions/providers/session_door_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/kiosk_screen.dart' show kioskClock, pumpKiosk;

final _l10n = AppLocalizationsEn();

const _studio = {'placeBooking': false, 'services': true, 'sessions': true};
const _mixed = {'placeBooking': true, 'services': true, 'sessions': true};

/// The door over one class under way, in which [memberId] holds a place; 'GOOD' is their badge.
InMemorySessionDoor _door(String memberId) {
  final now = kioskClock.now();
  return InMemorySessionDoor(
    InMemorySessionRoster(
      sessions: [
        SessionRoster(
          sessionId: 's-now',
          startsAt: now.subtract(const Duration(minutes: 10)),
          endsAt: now.add(const Duration(minutes: 50)),
          state: RosterSessionState.scheduled,
          service: 'Yoga',
          practitioner: 'Ana',
          capacity: 8,
          places: [
            RosterPlace(
              bookingId: 'b-1',
              memberId: memberId,
              person: 'x',
              state: RosterPlaceState.booked,
            ),
          ],
        ),
      ],
      mine: const {},
      now: kioskClock.now,
    ),
    memberOf: (token) => switch (token) {
      'GOOD' => memberId,
      'NOTHING' => 'member-without-place',
      _ => null,
    },
    opensBefore: const Duration(minutes: 30),
    closesAfter: const Duration(minutes: 30),
  );
}

/// The door, losing its first answer after acting, as a dropped connection does.
class _LosingDoor implements SessionDoorPort {
  _LosingDoor(this._inner);

  final SessionDoorPort _inner;
  bool _lost = false;

  @override
  Future<DoorCheckIn> checkIn(
    String workspaceId, {
    required String requestId,
    required String badgeToken,
  }) async {
    final done = await _inner.checkIn(
      workspaceId,
      requestId: requestId,
      badgeToken: badgeToken,
    );
    if (!_lost) {
      _lost = true;
      throw Exception('SocketException: connection reset');
    }
    return done;
  }
}

/// A member of the fixture business, by id and name: the person whose badge the door reads.
Future<MapEntry<String, String>> _someone() async =>
    (await FakeWorkspaceRepository.withWorkspace().fetchMemberNames('ws-1'))
        .entries
        .firstWhere((e) => e.value.isNotEmpty);

/// Presents [code] as a wedge scanner does: typed into the reader and ended with Enter.
Future<void> _present(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const ValueKey('kiosk-badge-field')), code);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  for (final (label, size) in [
    ('phone', const Size(390, 844)),
    ('tablet', const Size(1280, 800)),
  ]) {
    testWidgets(
      '$label: a studio with places off checks a person in at the door and greets them',
      (tester) async {
        final person = await _someone();
        await pumpKiosk(
          tester,
          featureFlags: _studio,
          size: size,
          extra: [sessionDoorPortProvider.overrideWithValue(_door(person.key))],
        );
        expect(find.byType(SessionDoorScreen), findsOneWidget);
        expect(find.byType(KioskScreen), findsNothing);
        expect(find.text(_l10n.kioskDoorTitle), findsOneWidget);
        // the door is the tablet's only screen: no way back to a plan it does not have
        expect(find.byKey(const ValueKey('kiosk-door-back')), findsNothing);

        await _present(tester, 'GOOD');
        expect(find.byType(SessionDoorGreeting), findsOneWidget);
        expect(find.text(_l10n.kioskDoorCheckedIn), findsOneWidget);
        expect(find.text(person.value), findsOneWidget);
        expect(tester.takeException(), isNull);
        // the greeting goes by itself, and the next person finds an empty reader
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('kiosk-success-card')), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );
      },
    );
  }

  testWidgets('the refusals are said by name, and nobody is greeted', (
    tester,
  ) async {
    final person = await _someone();
    final door = _door(person.key);
    await pumpKiosk(
      tester,
      featureFlags: _studio,
      extra: [sessionDoorPortProvider.overrideWithValue(door)],
    );

    await _present(tester, 'UNKNOWN');
    expect(find.text(_l10n.refusalSessionRosterBadgeUnknown), findsOneWidget);
    await _present(tester, 'NOTHING');
    expect(find.text(_l10n.refusalSessionRosterNoBooking), findsOneWidget);
    door.enrolled = false;
    await _present(tester, 'GOOD');
    expect(find.text(_l10n.kioskDoorTabletRefused), findsOneWidget);
    expect(find.byKey(const ValueKey('kiosk-success-card')), findsNothing);
  });

  testWidgets(
    'a lost answer says so; the same badge again checks the person in once',
    (tester) async {
      final person = await _someone();
      await pumpKiosk(
        tester,
        featureFlags: _studio,
        extra: [
          sessionDoorPortProvider.overrideWithValue(
            _LosingDoor(_door(person.key)),
          ),
        ],
      );

      await _present(tester, 'GOOD');
      expect(find.text(_l10n.kioskDoorLost), findsOneWidget);
      expect(find.byKey(const ValueKey('kiosk-success-card')), findsNothing);
      await _present(tester, 'GOOD');
      expect(find.text(_l10n.kioskDoorCheckedIn), findsOneWidget);
    },
  );

  testWidgets(
    'a business with places keeps its plan, without a door while sessions are off',
    (tester) async {
      await pumpKiosk(tester);
      expect(find.byType(KioskScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('kiosk-door-button')), findsNothing);
    },
  );

  testWidgets(
    'with places and sessions, the door opens over the plan and closes back to it',
    (tester) async {
      final person = await _someone();
      await pumpKiosk(
        tester,
        featureFlags: _mixed,
        extra: [sessionDoorPortProvider.overrideWithValue(_door(person.key))],
      );
      expect(find.byType(KioskScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('kiosk-door-button')));
      await tester.pumpAndSettle();
      expect(find.byType(SessionDoorScreen), findsOneWidget);
      await _present(tester, 'GOOD');
      expect(find.text(_l10n.kioskDoorCheckedIn), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('kiosk-door-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kiosk-door-back')));
      await tester.pumpAndSettle();
      expect(find.byType(SessionDoorScreen), findsNothing);
      expect(find.byKey(const ValueKey('kiosk-plan-canvas')), findsOneWidget);
    },
  );

  testWidgets(
    'a terminal with neither places nor sessions says there is nothing to check in to',
    (tester) async {
      await pumpKiosk(tester, featureFlags: const {'placeBooking': false});
      expect(find.text(_l10n.kioskNothingToCheckIn), findsOneWidget);
    },
  );
}
