// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking, an event or an invoice picked into a message while the app is being filmed: the list it is picked from and
// the message being written show the invented name, and what is sent carries the true one.
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_note_composer.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';
import '../money/support/filmed_documents.dart';

/// The kinds of record that name a person, by the button that opens their list, and the record picked there.
const Map<String, String> _records = {
  'reservation': 'res-1',
  'alert': 'event-1',
  'validation': 'event-1',
  'invoice': 'inv-1',
};

/// Colette's desk this morning.
final _booking = Reservation(
  id: 'res-1',
  workspaceId: 'ws-1',
  seatId: 'seat-4',
  memberId: 'member-1',
  startsAt: WorkspaceTime.at(kTestNow.year, kTestNow.month, kTestNow.day, 9),
  endsAt: WorkspaceTime.at(kTestNow.year, kTestNow.month, kTestNow.day, 18),
  status: ReservationStatus.checkedIn,
);

/// A request about Colette that waits for a decision.
final _request = WorkspaceEvent(
  id: 'event-1',
  workspaceId: 'ws-1',
  type: EventType.payment,
  action: EventAction.created,
  actorMemberId: 'member-1',
  subjectMemberId: 'member-1',
  payload: const {},
  status: EventStatus.pending,
  createdAt: kTestNow,
);

void main() {
  for (final MapEntry(key: kind, value: id) in _records.entries) {
    testWidgets('$kind: picked and written under the invented name, sent with the true one', (tester) async {
      String? sent;
      await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (_, ref, _) {
              // the pages around a message have read these long before somebody writes one
              ref
                ..watch(currentWorkspaceProvider)
                ..watch(myMemberProvider)
                ..watch(memberNamesProvider)
                ..watch(eventsProvider);
              return MemberNoteComposer(
                autofocus: false,
                onSend: (body) async {
                  sent = body;
                  return false;
                },
              );
            },
          ),
        ),
        overrides: [
          ...standardTestOverrides(
            workspace: filmedBusiness({'rich_message_refs'}, 'FR'),
            money: await filmedBooks(),
            floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
            reservations: FakeReservationRepository()..reservations.add(_booking),
            events: FakeEventRepository()..events.add(_request),
          ),
          recordingSwitch(start: true).override,
        ],
        size: const Size(700, 1400),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('member-note-ref-$kind')));
      await tester.pumpAndSettle();
      final trueName = find.textContaining(RegExp('Colette|Marchand', caseSensitive: false), findRichText: true);
      final invented = find.textContaining(inventedColette, findRichText: true);
      expect(invented, findsWidgets, reason: 'the list');
      expect(trueName, findsNothing, reason: 'the list');

      await tester.tap(find.byWidgetPredicate((w) => w.key.toString().endsWith("-$id'>]")));
      await tester.pumpAndSettle();
      expect(invented, findsWidgets, reason: 'the message being written');
      expect(trueName, findsNothing, reason: 'the message being written');

      await tester.tap(find.byKey(const ValueKey('member-note-send')));
      await tester.pumpAndSettle();
      expect(sent, allOf(contains(colette), contains(id), isNot(contains(inventedColette))));
    });
  }
}
