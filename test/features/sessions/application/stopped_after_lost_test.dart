// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every session command sent again after a lost answer, to a server that is too slow and undoes that second attempt:
// the first may stand, so the command is still without an answer and keeps its request id. Stopped the first time, it
// was not done, and the next one is a new request. An answer that did not come in time is lost, never a refusal.
import 'dart:async' show TimeoutException;

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/sessions/application/appointment_reassign_commands.dart';
import 'package:deskilo/features/sessions/application/business_cancel_commands.dart';
import 'package:deskilo/features/sessions/application/client_booking_commands.dart';
import 'package:deskilo/features/sessions/application/desk_task_commands.dart';
import 'package:deskilo/features/sessions/application/place_settle_commands.dart';
import 'package:deskilo/features/sessions/application/session_booking_commands.dart';
import 'package:deskilo/features/sessions/application/session_door_commands.dart';
import 'package:deskilo/features/sessions/application/session_join_request_commands.dart';
import 'package:deskilo/features/sessions/application/session_plan_commands.dart';
import 'package:deskilo/features/sessions/application/session_room_reservation_commands.dart';
import 'package:deskilo/features/sessions/application/session_roster_commands.dart';
import 'package:deskilo/features/sessions/domain/appointment_reassign.dart';
import 'package:deskilo/features/sessions/domain/business_cancel.dart';
import 'package:deskilo/features/sessions/domain/client_booking.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_desk_tasks.dart';
import 'package:deskilo/features/sessions/domain/session_door.dart';
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _stopped = PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);

/// A server every command fails on with [error]; the request ids it was sent.
class _Server {
  /// No answer in time: the server may have acted all the same.
  Exception error = TimeoutException('no answer');
  final sent = <String>[];

  /// Records the request id of [call] and fails.
  Never fail(Invocation call) {
    if (call.namedArguments[#requestId] case final String id) sent.add(id);
    throw error;
  }
}

/// A port of [server], whatever it is asked.
abstract class _Port {
  _Port(this.server);

  final _Server server;

  @override
  dynamic noSuchMethod(Invocation invocation) => server.fail(invocation);
}

class _Bookings extends _Port implements SessionBookingPort {
  _Bookings(super.server);
}

class _Joins extends _Port implements SessionJoinRequestPort {
  _Joins(super.server);
}

class _Settlements extends _Port implements PlaceSettlementPort {
  _Settlements(super.server);
}

class _Cancels extends _Port implements BusinessCancelPort {
  _Cancels(super.server);
}

class _Rooms extends _Port implements SessionRoomReservationPort {
  _Rooms(super.server);
}

class _Door extends _Port implements SessionDoorPort {
  _Door(super.server);
}

class _Rosters extends _Port implements SessionRosterPort {
  _Rosters(super.server);
}

class _Changes extends _Port implements SessionChangeSetPort {
  _Changes(super.server);
}

class _Reassigns extends _Port implements AppointmentReassignPort {
  _Reassigns(super.server);
}

class _Tasks extends _Port implements DeskTasksPort {
  _Tasks(super.server);
}

class _Clients extends _Port implements ClientBookingPort {
  _Clients(super.server);
}

/// Whether [outcome] says that no answer came: a lost outcome, or an error the form never words as nothing saved.
bool _unknown(Object? outcome) => switch (outcome) {
  SessionCommandLost() ||
  JoinCommandLost() ||
  PlaceSettleLost() ||
  BusinessCancelLost() ||
  RoomCommandLost() ||
  DoorLost() ||
  RosterCommandLost() ||
  ClientBookingLost() => true,
  (published: _, refusal: _, :final bool lost) => lost,
  final Exception e => knownRefusalText(AppLocalizationsEn(), e) != AppLocalizationsEn().failureServerTooSlow,
  _ => false,
};

const _clara = ExistingClient(SessionClient(memberId: 'm-1', name: 'Clara'));
const _task = (task: DeskTask.giveBack, memberId: 'm-1', choice: 'u-1', reason: 'ill', from: null, to: null);
const _move = (sessionId: 's-1', practitionerId: 'p-1', roomId: null);

/// One command of each kind over a server, to be sent as often as the test wants.
final _commands = <String, Future<Object?> Function() Function(_Server server)>{
  'booking': (s) {
    final c = SessionBookingCommands(_Bookings(s));
    return () => c.book('ws-1', sessionId: 's-1', memberId: 'm-1');
  },
  'join request': (s) {
    final c = SessionJoinRequestCommands(_Joins(s));
    return () => c.withdraw('ws-1', joinRequestId: 'j-1');
  },
  'end of a subscription': (s) {
    final c = DeskTaskCommands(_Tasks(s));
    return () => c.endSubscription('ws-1', subscriptionId: 's-1', revision: 1, from: DateTime(2027, 2));
  },
  'place settlement': (s) {
    final c = PlaceSettleCommands(_Settlements(s));
    return () => c.settle('ws-1', bookingId: 'b-1', how: SettleHow.pass);
  },
  'cancellation by the business': (s) {
    final c = BusinessCancelCommands(_Cancels(s));
    return () => c.cancel('ws-1', bookingId: 'b-1', compensationMinor: 0);
  },
  'room reservation': (s) {
    final c = SessionRoomReservationCommands(_Rooms(s));
    return () => c.cancel('ws-1', reservationId: 'r-1');
  },
  'door': (s) {
    final c = SessionDoorCommands(_Door(s));
    return () => c.checkIn('ws-1', badgeToken: 'badge');
  },
  'roster': (s) {
    final c = SessionRosterCommands(_Rosters(s));
    return () => c.checkIn('ws-1', bookingId: 'b-1');
  },
  'publication': (s) {
    final c = SessionPlanCommands(_Changes(s));
    return () => c.publish('ws-1', const SessionChangeSet(id: 'd-1', revision: 1));
  },
  'reassignment': (s) {
    final c = AppointmentReassignCommands(_Reassigns(s));
    return () => c.send('ws-1', _move);
  },
  'desk task': (s) {
    final c = DeskTaskCommands(_Tasks(s));
    return () => c.send('ws-1', _task);
  },
  'booking for a client': (s) {
    final c = ClientBookingCommands(_Clients(s));
    return () => c.book('ws-1', sessionId: 's-1', client: _clara);
  },
};

void main() {
  for (final MapEntry(key: what, value: over) in _commands.entries) {
    test('$what: stopped after a lost answer, it is still without an answer and keeps its request', () async {
      final server = _Server();
      final send = over(server);
      expect(_unknown(await send()), isTrue);
      server.error = _stopped;
      expect(_unknown(await send()), isTrue, reason: 'only the second attempt was undone');
      expect(_unknown(await send()), isTrue);
      expect(server.sent, hasLength(3));
      expect(server.sent.toSet(), hasLength(1));
    });

    test('$what: stopped the first time, it was not done, and the next is a new request', () async {
      final server = _Server()..error = _stopped;
      final send = over(server);
      expect(_unknown(await send()), isFalse);
      await send();
      expect(server.sent.toSet(), hasLength(2));
    });
  }
}
