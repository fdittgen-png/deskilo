// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a request sent again under its id says: once an answer to it did not come, a server that stops the next attempt
// proves nothing about the first, until a look or a definite answer settles it.
import 'dart:async' show TimeoutException;

import 'package:deskilo/core/backend/sent_requests.dart';
import 'package:deskilo/core/backend/write_may_be_saved.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:flutter_test/flutter_test.dart';

const _lost = CommandUnreached<int>(TransportFailure('gone', code: PgCode.adminShutdown));
const _stopped = CommandUnreached<int>(TransportFailure('stopped', code: PgCode.queryCanceled, nothingDone: true));

/// Whether [outcome] says for certain that nothing was done.
bool _nothingDone(CommandOutcome<int> outcome) => outcome is CommandUnreached<int> && outcome.nothingDone;

void main() {
  late SentRequests sent;
  setUp(() => sent = SentRequests());

  test('a first attempt the server stopped did nothing, and so did the next', () {
    expect(sent.read('a', _stopped), same(_stopped));
    expect(sent.read('a', _stopped), same(_stopped));
  });

  test('stopped after a lost answer it stays unknown, each time, and for that request alone', () {
    expect(sent.read('a', _lost), same(_lost));
    final trace = StackTrace.current;
    final again = sent.read('a', CommandUnreached<int>(_stopped.failure, stack: trace));
    expect(_nothingDone(again), isFalse);
    expect((again as CommandUnreached<int>).stack, same(trace));
    expect(_nothingDone(sent.read('a', _stopped)), isFalse);
    expect(_nothingDone(sent.read('b', _stopped)), isTrue);
  });

  test('an answer that could not be read, or a fault of the app, leaves the request unknown too', () {
    for (final (id, failure) in const [('a', Unreadable('shape')), ('b', Defect('bug'))]) {
      sent.read(id, CommandUnreached<int>(failure));
      expect(_nothingDone(sent.read(id, _stopped)), isFalse, reason: '$failure');
    }
  });

  test('a definite answer settles it', () {
    for (final (id, settled) in const <(String, CommandOutcome<int>)>[
      ('a', CommandDone(1)),
      ('b', CommandHeld('e-1')),
      ('c', CommandRefused(Refusal(code: DkCode.dkc07))),
    ]) {
      sent.read(id, _lost);
      expect(sent.read(id, settled), same(settled));
      expect(_nothingDone(sent.read(id, _stopped)), isTrue, reason: '$settled');
    }
  });

  test('a refusal that the id already holds another request leaves it unknown', () {
    for (final code in const [DkCode.dkg30, DkCode.dkg31, DkCode.dkc15]) {
      sent.read(code, CommandRefused<int>(Refusal(code: code)));
      expect(_nothingDone(sent.read(code, _stopped)), isFalse, reason: code);
    }
  });

  test('a refusal of the app itself, raised before anything was sent, settles nothing', () {
    sent
      ..read('a', _lost)
      ..read('a', CommandRefused<int>(Refusal(message: 'not ready', cause: StateError('not ready'))));
    expect(_nothingDone(sent.read('a', _stopped)), isFalse);
  });

  test('a form that catches the error itself reads the same', () {
    expect(sent.answer('a', _stopped.failure), same(_stopped.failure));
    sent.answer('a', TimeoutException('no answer'));
    expect(sent.answer('a', _stopped.failure), isA<TransportFailure>().having((t) => t.nothingDone, 'nothing done', isFalse));
  });

  test('a sent request throws what it threw, or that it is not known once an earlier answer did not come', () async {
    Future<Object> thrown(Object error) async {
      try {
        await sent.send<int>('a', () => Future.error(error, StackTrace.current));
      } on Object catch (e, st) {
        expect(st.toString(), contains('sent_requests_test'));
        return e;
      }
      return 'done';
    }

    expect(await sent.send('a', () async => 3), 3);
    expect(await thrown(_stopped.failure), same(_stopped.failure));
    final lost = TimeoutException('no answer');
    expect(await thrown(lost), same(lost));
    expect(writeMayBeSaved(await thrown(_stopped.failure)), isTrue);
    await sent.send('a', () async => 3);
    expect(await thrown(_stopped.failure), same(_stopped.failure), reason: 'the answer settled the request');
  });

  test('a write stopped after another one of the same action leaves the action open', () async {
    await expectLater(
      afterFirstWrite(() async => throw _stopped.failure),
      throwsA(isA<TransportFailure>().having((t) => t.nothingDone, 'nothing done', isFalse)),
    );
    expect(await afterFirstWrite(() async => 3), 3);
  });
}
