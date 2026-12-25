// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A personal or a group message sent again after a lost answer is there once:
// the same rules are asked of the Demo and of the server's repository, and
// the messenger names the same request until the server has answered.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/core/ids/pending_send_ids.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/directory/application/messenger_actions.dart';
import 'package:deskilo/features/directory/data/supabase_messenger_repository.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/domain/messenger_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The app's own server and no other: every call goes to [client].
class _OwnServer implements ConnectedInstallations {
  _OwnServer(this.client);
  final SupabaseClient client;

  @override
  Future<T> use<T>(String source, Future<T> Function(SupabaseClient) action) =>
      action(client);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The two senders of the server, kept in memory: with their request ids, or
/// as an installation from before them ([knowsRequests] false).
class _Server {
  _Server({this.knowsRequests = true});
  final bool knowsRequests;

  final calls = <({String name, Map<String, Object?> params})>[];
  final messages = <({String request, String to, String body})>[];

  /// What the next call meets instead of an answer: a status with its body.
  ({int status, String body})? refuseNext;

  late final client = SupabaseClient(
    'http://localhost:54321',
    'anon-key',
    httpClient: MockClient((request) async {
      final name = request.url.pathSegments.last;
      final params = jsonDecode(request.body) as Map<String, Object?>;
      calls.add((name: name, params: params));
      final (status, body) = _answer(name, params);
      return http.Response(
        body,
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );

  (int, String) _refused(String code, [int status = 400]) => (
    status,
    jsonEncode({'code': code, 'message': 'refused', 'details': null, 'hint': null}),
  );

  (int, String) _answer(String name, Map<String, Object?> params) {
    final refusal = refuseNext;
    refuseNext = null;
    if (refusal != null) return (refusal.status, refusal.body);
    final to = (params['p_recipient'] ?? params['p_group'])! as String;
    final body = params['p_body']! as String;
    if (!name.endsWith('_v2')) {
      messages.add((request: '', to: to, body: body));
      return (200, jsonEncode(name == 'send_account_message' ? 'c-$to' : 'message-id'));
    }
    if (!knowsRequests) return _refused(PgCode.pgrstFunctionNotFound, 404);
    final id = params['p_request_id']! as String;
    final stands = messages.where((m) => m.request == id).firstOrNull;
    if (stands != null && (stands.to != to || stands.body != body)) {
      return _refused(DkCode.dkg07);
    }
    if (stands == null) messages.add((request: id, to: to, body: body));
    return (
      200,
      jsonEncode({
        'conversation_id': name == 'send_account_message_v2' ? 'c-$to' : to,
        'message_id': 'message-id',
      }),
    );
  }
}

/// The Demo, whose person ada is in the conversation c-ada.
FakeMessengerRepository _demo() => FakeMessengerRepository()
  ..inboxRows.add({'context_kind': 'account', 'context_id': 'c-ada', 'peer_id': 'ada'});

/// Forgets the answer of the first sends: they arrive, and nobody hears it.
class _LostAnswers extends FakeMessengerRepository {
  _LostAnswers(this.lost);
  int lost;
  final requestIds = <String>[];

  T _heard<T>(T answer) {
    if (lost-- > 0) throw TimeoutException('answer lost');
    return answer;
  }

  @override
  Future<String> sendAccountMessage(String recipient, String body, {required String requestId}) async {
    requestIds.add(requestId);
    return _heard(await super.sendAccountMessage(recipient, body, requestId: requestId));
  }

  @override
  Future<String> sendGroupMessage(String group, String body, {required String requestId}) async {
    requestIds.add(requestId);
    return _heard(await super.sendGroupMessage(group, body, requestId: requestId));
  }
}

/// Awaits a refusal and answers its code.
Future<String?> _refusal(Future<Object?> send) async {
  try {
    await send;
    return null;
  } on PostgrestException catch (e) {
    return e.code;
  }
}

/// What both sides must do with one request: [make] answers a repository and
/// how many messages it holds for a person or a group.
void _oneRequestOneMessage(
  String side,
  (MessengerRepository, int Function(MessageContextKind kind, String to)) Function() make,
) {
  group('$side: one request is one message', () {
    test('to a person', () async {
      final (repo, count) = make();
      expect(await repo.sendAccountMessage('ada', 'Hello', requestId: 'r-1'), 'c-ada');
      expect(await repo.sendAccountMessage('ada', 'Hello', requestId: 'r-1'), 'c-ada');
      expect(count(MessageContextKind.account, 'ada'), 1);
      expect(await _refusal(repo.sendAccountMessage('ada', 'Hello!', requestId: 'r-1')), DkCode.dkg07);
      expect(await _refusal(repo.sendAccountMessage('bea', 'Hello', requestId: 'r-1')), DkCode.dkg07);
      expect(count(MessageContextKind.account, 'ada'), 1);
      await repo.sendAccountMessage('ada', 'Hello', requestId: 'r-2');
      expect(count(MessageContextKind.account, 'ada'), 2, reason: 'another request is another message');
    });

    test('to a group', () async {
      final (repo, count) = make();
      expect(await repo.sendGroupMessage('g-1', 'Hello', requestId: 'r-1'), 'g-1');
      expect(await repo.sendGroupMessage('g-1', 'Hello', requestId: 'r-1'), 'g-1');
      expect(count(MessageContextKind.accountGroup, 'g-1'), 1);
      expect(await _refusal(repo.sendGroupMessage('g-1', 'Hello!', requestId: 'r-1')), DkCode.dkg07);
      expect(count(MessageContextKind.accountGroup, 'g-1'), 1);
      await repo.sendGroupMessage('g-1', 'Hello', requestId: 'r-2');
      expect(count(MessageContextKind.accountGroup, 'g-1'), 2);
    });
  });
}

void main() {
  _oneRequestOneMessage('the Demo', () {
    final demo = _demo();
    return (
      demo,
      (kind, to) =>
          (demo.threads[FakeMessengerRepository.threadKey(kind, kind == MessageContextKind.account ? 'c-$to' : to)] ??
                  const [])
              .length,
    );
  });
  _oneRequestOneMessage('the server', () {
    final server = _Server();
    return (
      SupabaseMessengerRepository(_OwnServer(server.client), ''),
      (kind, to) => server.messages.where((m) => m.to == to).length,
    );
  });

  group('the messenger names its request', () {
    for (final (kind, contextId, thread) in [
      (MessageContextKind.account, '', 'ada'),
      (MessageContextKind.accountGroup, 'g-1', 'g-1'),
    ]) {
      Future<String> send(MessengerActions actions, String body) => actions.send(
        kind: kind,
        contextId: contextId,
        peer: kind == MessageContextKind.account ? 'ada' : null,
        body: body,
      );

      test('${kind.name}: sent again after a lost answer it is there once', () async {
        final repo = _LostAnswers(1);
        final actions = MessengerActions(repo, sendIds: PendingSendIds());
        await expectLater(send(actions, 'Hello'), throwsA(isA<TimeoutException>()));
        await send(actions, 'Hello');
        expect(repo.requestIds.toSet(), hasLength(1));
        expect(repo.threads[FakeMessengerRepository.threadKey(kind, thread)], hasLength(1));

        await send(actions, 'Hello');
        expect(repo.requestIds.last, isNot(repo.requestIds.first), reason: 'answered: the next one is a new message');
        expect(repo.threads[FakeMessengerRepository.threadKey(kind, thread)], hasLength(2));
      });

      test('${kind.name}: a changed text is another request', () async {
        final repo = _LostAnswers(1);
        final actions = MessengerActions(repo, sendIds: PendingSendIds());
        await expectLater(send(actions, 'Hello'), throwsA(isA<TimeoutException>()));
        await send(actions, 'Hello Ada');
        expect(repo.requestIds.toSet(), hasLength(2));
      });
    }
  });

  group('an installation without the functions that name a request', () {
    late TraceLogger traced;
    setUp(() {
      final before = TraceLogger.instance;
      TraceLogger.instance = traced = TraceLogger();
      addTearDown(() => TraceLogger.instance = before);
    });

    test('gets the released calls, and the trace says so once', () async {
      final server = _Server(knowsRequests: false);
      final repo = SupabaseMessengerRepository(_OwnServer(server.client), '');
      expect(await repo.sendAccountMessage('ada', 'Hello', requestId: 'r-1'), 'c-ada');
      expect(await repo.sendAccountMessage('ada', 'Again', requestId: 'r-2'), 'c-ada');
      expect(await repo.sendGroupMessage('g-1', 'Hello', requestId: 'r-3'), 'g-1');
      expect([for (final c in server.calls) c.name], [
        'send_account_message_v2',
        'send_account_message',
        'send_account_message_v2',
        'send_account_message',
        'send_account_group_message_v2',
        'send_account_group_message',
      ]);
      expect(server.calls[1].params.keys, ['p_recipient', 'p_body', 'p_expected_account']);
      expect(server.calls[5].params.keys, ['p_group', 'p_body', 'p_expected_account']);
      expect(traced.entries, hasLength(2), reason: 'once for each function');
      expect(traced.entries.map((e) => '${e.message} ${e.error}').join(), isNot(contains('Hello')));
    });

    test('a refusal, a gateway and a function missing inside the server lead to no released call', () async {
      for (final (status, body) in [
        (400, jsonEncode({'code': DkCode.dkn03, 'message': 'recipient unavailable'})),
        (502, '<html>502 Bad Gateway</html>'),
        (404, jsonEncode({'code': PgCode.undefinedFunction, 'message': 'function x() does not exist'})),
      ]) {
        final server = _Server()..refuseNext = (status: status, body: body);
        final repo = SupabaseMessengerRepository(_OwnServer(server.client), '');
        await expectLater(
          repo.sendAccountMessage('ada', 'Hello', requestId: 'r-1'),
          throwsA(isA<PostgrestException>()),
        );
        expect([for (final c in server.calls) c.name], ['send_account_message_v2']);
      }
      expect(traced.entries, isEmpty);
    });
  });
}
