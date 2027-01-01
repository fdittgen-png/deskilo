// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One id for what was asked until its outcome is known: after a lost answer the same request goes out again, whoever
// asks for it; any definite answer is followed by a new one, and so is another content. The first save of a document
// makes one document, also when it is edited before the lost answer was fetched.
import 'dart:async';

import 'package:deskilo/core/backend/open_requests.dart';
import 'package:deskilo/core/backend/open_requests_provider.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/failure/request_unanswered.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _lost = TimeoutException('the answer is lost');
const _stopped = PostgrestException(message: 'too slow', code: PgCode.queryCanceled);
const _refused = PostgrestException(message: 'not allowed', code: DkCode.dkn01);

class _Session implements SessionSource {
  _Session(this.currentUserId);

  @override
  String? currentUserId;
  final _said = StreamController<String?>.broadcast(sync: true);

  void says(String? id) => _said.add(currentUserId = id);

  @override
  Stream<String?> authStateChanges() async* {
    yield currentUserId;
    yield* _said.stream;
  }
}

void main() {
  group('a request', () {
    late OpenRequests requests;
    late List<String> ids;
    setUp(() {
      requests = OpenRequests();
      ids = [];
    });

    Future<String> ask(Object asks, [Object? error]) => requests.send(asks, (id) async {
      ids.add(id);
      if (error != null) Error.throwWithStackTrace(error, StackTrace.current);
      return 'done';
    });

    test('goes out under the same id until it is answered', () async {
      await expectLater(ask('a', _lost), throwsA(isA<RequestUnanswered>()));
      // a server that stops this attempt says nothing about the first
      await expectLater(ask('a', _stopped), throwsA(isA<RequestUnanswered>()));
      expect(await ask('a'), 'done');
      expect(ids.toSet(), hasLength(1));
      await ask('a');
      expect(ids.toSet(), hasLength(2), reason: 'answered: the next one is another request');
    });

    test('with another content is another request', () async {
      await expectLater(ask(('share', 'ben', 50), _lost), throwsA(isA<RequestUnanswered>()));
      await ask(('share', 'ben', 40));
      await ask(('share', 'ben', 50));
      expect(ids[1], isNot(ids[0]));
      expect(ids[2], ids[0]);
    });

    test('refused, held for a decision or undone by the server is answered', () async {
      for (final error in [_refused, const PendingValidationException('e-1'), _stopped]) {
        ids.clear();
        await expectLater(ask('a', error), throwsA(same(error)));
        await ask('a');
        expect(ids.toSet(), hasLength(2), reason: '$error');
      }
    });

    test('without an answer is a lost connection to whoever asks what failed', () async {
      final outcome = await runCommand(() => ask('a', _lost));
      expect(outcome, isA<CommandUnreached<String>>());
      expect((outcome as CommandUnreached<String>).nothingDone, isFalse);
    });
  });

  test('the unanswered requests stay with the account: one that signs in starts with none', () async {
    final session = _Session('ada');
    final container = ProviderContainer(overrides: [sessionSourceProvider.overrideWithValue(session)]);
    addTearDown(container.dispose);
    final ids = <String>[];
    Future<void> ask() async {
      final sent = container.read(openRequestsProvider).send('a', (id) async {
        ids.add(id);
        throw _lost;
      });
      await expectLater(sent, throwsA(isA<RequestUnanswered>()));
      await container.pump();
    }

    container.listen(openRequestsProvider, (_, _) {});
    await ask();
    session.says('ada'); // the session is read again
    await container.pump();
    await ask();
    expect(ids.toSet(), hasLength(1));
    session.says('ben');
    await container.pump();
    await ask();
    expect(ids.toSet(), hasLength(2));
  });

  group('a first save', () {
    late FirstSave<String, String> first;
    late List<(String, String)> made;
    late List<(String, String)> changed;
    Object? error;
    setUp(() {
      first = FirstSave((document) => document);
      made = [];
      changed = [];
      error = null;
    });

    Future<String> save(String document) => first.save(
      document,
      make: (document, id) async {
        made.add((document, id));
        if (error case final error?) Error.throwWithStackTrace(error, StackTrace.current);
        return 'made';
      },
      change: (document, made) async {
        changed.add((document, made));
        if (error case final error?) Error.throwWithStackTrace(error, StackTrace.current);
        return 'changed';
      },
    );

    test('sent again as it was asks for the same document', () async {
      error = _lost;
      await expectLater(save('a'), throwsA(same(_lost)));
      error = null;
      expect(await save('a'), 'made');
      expect(made, [('a', made.first.$2), ('a', made.first.$2)]);
      expect(changed, isEmpty);
    });

    test('edited after a lost answer writes the edit on the document that is there', () async {
      error = _lost;
      await expectLater(save('a'), throwsA(same(_lost)));
      error = null;
      expect(await save('b'), 'changed');
      expect(made, [('a', made.first.$2), ('a', made.first.$2)]);
      expect(changed, [('b', 'made')]);
      // settled: a later first save is another document
      await save('a');
      expect(made.last.$2, isNot(made.first.$2));
    });

    test('whose edit got no answer either still knows its document', () async {
      error = _lost;
      await expectLater(save('a'), throwsA(same(_lost)));
      await expectLater(save('b'), throwsA(anything));
      error = null;
      await save('b');
      expect({for (final (_, id) in made) id}, hasLength(1));
      expect(changed, [('b', 'made')]);
    });

    test('refused when the lost one is asked for was never made: the edit is a document of its own', () async {
      error = _lost;
      await expectLater(save('a'), throwsA(same(_lost)));
      error = _refused;
      await expectLater(save('b'), throwsA(same(_refused)));
      expect([for (final (document, _) in made) document], ['a', 'a', 'b']);
      expect(made[2].$2, isNot(made[0].$2));
      expect(changed, isEmpty);
    });
  });
}
