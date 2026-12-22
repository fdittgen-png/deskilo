// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Settling an open class place: the request id is kept while an answer is missing and used again by the next try, a
// refusal ends the intent, and the facts of a place are read only when the roster tells them.
import 'package:deskilo/features/sessions/application/place_settle_commands.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';

/// A port that answers with what [answers] holds, in order, and keeps the request ids it was sent.
class _Port implements PlaceSettlementPort {
  _Port(this.answers);

  final List<Object> answers;
  final sent = <String>[];

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) async {
    sent.add('$bookingId ${how.wire} $requestId');
    final answer = answers.removeAt(0);
    if (answer is PlacePaidBy) return answer;
    return Future.error(answer);
  }
}

class _Dropped implements Exception {}

void main() {
  PlaceSettleCommands commands(_Port port) {
    var n = 0;
    return PlaceSettleCommands(port, newId: () => 'r${++n}', isLost: (e) => e is _Dropped);
  }

  test('a lost answer is asked again under the same request id', () async {
    final port = _Port([_Dropped(), const PlacePaidBy(PlacePaidKind.invoice, number: 'INV-1')]);
    final c = commands(port);
    expect(await c.settle('ws', bookingId: 'b', how: SettleHow.invoice), isA<PlaceSettleLost>());
    final done = await c.settle('ws', bookingId: 'b', how: SettleHow.invoice);
    expect((done as PlaceSettled).paidBy.number, 'INV-1');
    expect(port.sent, ['b invoice r1', 'b invoice r1']);
  });

  test('a refusal ends the intent, and another way is another request', () async {
    final port = _Port([StateError('refused'), const PlacePaidBy(PlacePaidKind.pass, left: 4)]);
    final c = commands(port);
    expect(await c.settle('ws', bookingId: 'b', how: SettleHow.invoice), isA<PlaceSettleRefused>());
    expect(await c.settle('ws', bookingId: 'b', how: SettleHow.pass), isA<PlaceSettled>());
    expect(port.sent, ['b invoice r1', 'b pass r2']);
  });

  test('a place without payment facts is not a place that owes nothing', () {
    const base = {'booking_id': 'b', 'member_id': 'm', 'person': 'Ada', 'state': 'attended'};
    expect(RosterPlace.fromJson(base).payment, isNull);
    final open = RosterPlace.fromJson(const {...base, 'open_minor': 2000, 'currency': 'EUR', 'paid_by': null, 'pass_held': true}).payment!;
    expect((open.openMinor, open.currency, open.paidBy, open.passHeld), (2000, 'EUR', null, true));
    final paid = RosterPlace.fromJson(const {
      ...base,
      'open_minor': null,
      'currency': 'EUR',
      'paid_by': {'kind': 'session_pass', 'name': 'Ten classes', 'left': 9},
      'pass_held': false,
    }).payment!;
    expect((paid.openMinor, paid.paidBy!.kind, paid.paidBy!.left), (null, PlacePaidKind.pass, 9));
  });
}
