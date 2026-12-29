// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A check-in made offline, delivered while the business is at rest: it stays on the device and goes with the next delivery
// after waking, under the same request id, and the entries behind it are still tried. The same holds when the server is busy.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/application/roster_outbox.dart';
import 'package:deskilo/features/sessions/domain/roster_outbox.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _owner = RosterOutboxOwner(installation: 'i', account: 'a', workspaceId: 'w');

/// The queue of a device, in memory.
class _Store implements RosterOutboxStore {
  String? text;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> write(String? text) async => this.text = text;
}

/// A server that refuses with the codes of [refusals] by booking, and notes the request ids it was sent.
class _Server implements SessionRosterPort {
  final refusals = <String, String>{};
  final asked = <String>[];

  /// The answer to one command for [bookingId], or its refusal.
  Future<RosterAnswer> _answer(String requestId, String bookingId) async {
    asked.add(requestId);
    if (refusals[bookingId] case final code?) throw PostgrestException(message: 'no', code: code);
    return RosterAnswer(bookingId: bookingId, state: RosterPlaceState.of(null));
  }

  @override
  Future<RosterAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) =>
      _answer(requestId, bookingId);

  @override
  Future<RosterAnswer> markAttendance(String workspaceId,
          {required String requestId, required String bookingId, required bool came}) =>
      _answer(requestId, bookingId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A command for booking [n] that waits on the device.
RosterOutboxEntry _entry(String n, [RosterOutboxAct act = RosterOutboxAct.checkIn]) => RosterOutboxEntry(
  requestId: 'r$n',
  correctionId: 'c$n',
  act: act,
  bookingId: 'b$n',
  sessionId: 's',
  installation: 'i',
  account: 'a',
  workspaceId: 'w',
);

void main() {
  for (final code in const [DkCode.dkr24, DkCode.dkr25]) {
    for (final act in RosterOutboxAct.values) {
      test('${act.name} refused with $code waits for the next delivery, and the one behind it is still sent', () async {
        final server = _Server()..refusals['b1'] = code;
        final outbox = RosterOutbox(_Store(), server);
        await outbox.queue(_entry('1', act));
        await outbox.queue(_entry('2'));

        final first = await outbox.deliver(_owner);
        expect((first.sent, first.refused, first.waiting), (1, 0, 1));
        expect([for (final e in await outbox.entries(_owner)) (e.requestId, e.mark)], [('r1', RosterOutboxMark.unsent)]);

        server.refusals.clear();
        final second = await outbox.deliver(_owner);
        expect((second.sent, second.refused, second.waiting), (1, 0, 0));
        expect(server.asked, ['r1', 'r2', 'r1']);
        expect(await outbox.entries(_owner), isEmpty);
      });
    }
  }

  test('a refusal that stays true still takes the entry off the device', () async {
    final server = _Server()..refusals['b1'] = DkCode.dko13;
    final outbox = RosterOutbox(_Store(), server);
    await outbox.queue(_entry('1'));
    expect((await outbox.deliver(_owner)).refused, 1);
    expect(await outbox.entries(_owner), isEmpty);
  });
}
