// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you asks the server for each thing once when it opens. Its list
// is put together again each time one of its parts answers, so a part that
// asks the server itself, instead of watching a kept read, would ask as many
// times as there are answers. Runs over every source the app registers, with
// the app's own repositories and a server whose answers arrive one after the
// other.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../helpers/content_range.dart';
import '../../helpers/test_workspace_context.dart';

/// Asked twice for two different things: on which installation the person's
/// own documents are at home, and on which one those of the open business are.
const _askedByTwoParts = {'GET /rest/v1/installation_identity?select=installation_id ': 2};

/// How many requests one opening of every source takes: the figures of sixteen sources are one of them, and so are the orders
/// between two servers, which the suppliers' and the customers' side read once together. One asks for the owner whether the business has
/// moved, which the app reads anyway to know its first page. What stopped outside DesKilo is one read for its six sources, and one more
/// asks whether the person is an operator of the server, who alone is told of a refused message. The customers are one, read in
/// France to say of how many nobody has stated whether they buy as a consumer or as a professional.
const _requests = 37;

/// The same on a server without the figures: every source reads its own list, after the one question that finds it out. The payments
/// take a question more: that server does not know the records of each refund either.
const _requestsWithoutFigures = 54;

/// A server that has nothing waiting and notes every request. It holds its
/// answers until [answerNext] hands them out, so no two arrive together.
class _Server {
  _Server({required this.figures});

  /// Whether this server has the read of the figures.
  final bool figures;

  /// The requests so far: what was asked, with its filters and its body.
  final asked = <String>[];

  /// The requests that wait for their answer, oldest first.
  final _held = <Completer<void>>[];

  /// Whether a request still waits.
  bool get holds => _held.isNotEmpty;

  /// Answers the request that has waited longest.
  void answerNext() => _held.removeAt(0).complete();

  late final client = SupabaseClient(
    'https://attention.example',
    'sb_publishable_attention',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: OwnWritesClient(MockClient((request) async {
      asked.add('${request.method} ${request.url.path}?${request.url.query} ${request.body}');
      final turn = Completer<void>();
      _held.add(turn);
      await turn.future;
      // a server without the figures is older than the records of each refund too
      final missing = !figures && (request.url.path.endsWith('/workspace_waiting_v1') || request.url.path.endsWith('/payment_adjustments_v1'));
      return http.Response(
        jsonEncode(switch (request.url.path.split('/').last) {
          'installation_identity' => {'installation_id': 'inst-1'},
          'workspace_waiting_v1' when figures => {'figures': <String, Object?>{}, 'failed': <String>[]},
          'workspace_waiting_v1' || 'payment_adjustments_v1' when missing => {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'},
          _ => const <Object?>[],
        }),
        missing ? 404 : 200,
        headers: {'content-type': 'application/json', ...contentRange(0)},
        request: request,
      );
    })),
  );
}

void main() {
  // the server of an installation takes its migrations when its operator does
  _opensOnce(figures: true);
  _opensOnce(figures: false);
}

/// Opens every source on a server with the [figures] or without them, and counts what is asked.
void _opensOnce({required bool figures}) {
  test('opening What needs you sends no request a second time, whatever the source, on a server '
      '${figures ? 'with' : 'without'} the figures', () async {
    final server = _Server(figures: figures);
    final container = ProviderContainer(
      // A read this server cannot answer is not tried again: that would be a
      // second request for another reason.
      retry: (_, _) => null,
      overrides: [
        ...attentionFromFeatures,
        waitingFiguresFromServer,
        authRepositoryProvider.overrideWithValue(FakeAuthRepository.signedIn()),
        clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))),
        testContextClients(client: server.client),
        currentWorkspaceProvider.overrideWith(
          (ref) async => const Workspace(
            id: 'ws-1',
            name: 'Space',
            countryCode: 'FR',
            currencyCode: 'EUR',
            timezone: 'Europe/Paris',
            inviteCode: '',
          ),
        ),
        myMemberProvider.overrideWith(
          (ref) async => const Member(
            id: 'member-1',
            workspaceId: 'ws-1',
            userId: 'user-1',
            isAdmin: true,
            isOwner: true,
            status: MemberStatus.active,
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        testReadyWorkspaceContext(),
      ],
    );
    addTearDown(container.dispose);
    container.listen(attentionProvider, (_, _) {});

    await pumpEventQueue();
    // Until nothing is asked any more; a list that never comes to rest fails
    // below instead of running on.
    while (server.holds && server.asked.length < 500) {
      server.answerNext();
      await pumpEventQueue();
    }

    final times = <String, int>{};
    for (final request in server.asked) {
      times.update(request, (n) => n + 1, ifAbsent: () => 1);
    }
    // a bare "eq." or an empty id in the body: the business was not known yet
    expect(
      [for (final r in times.keys) if (RegExp(r'workspace_id=eq\.(&| |$)|"p_workspace(_id)?":""').hasMatch(r)) r],
      isEmpty,
      reason: 'nothing is asked before the business is known',
    );
    expect(server.asked, hasLength(figures ? _requests : _requestsWithoutFigures), reason: 'the requests of one opening');
    expect(times.keys.where((r) => r.contains('workspace_waiting_v1')), hasLength(1), reason: 'the sources ask together');
    expect(times.keys.where((r) => r.contains('stopped_outside_v1')).map((r) => 'cardPayments'.allMatches(r).length), [1], reason: 'what stopped outside is one read');
    final payments = times.keys.where((r) => r.contains('payment_intents')).toList();
    expect(payments, hasLength(figures ? 0 : 1), reason: 'the reversed payments are read by one request, or counted by the server');
    if (!figures) {
      expect(
        payments.single,
        allOf(contains('status=eq.reversed'), contains('reversal_reviewed_at=is.null')),
        reason: 'the server selects them, not the app among all payments',
      );
    }
    expect({
      for (final MapEntry(:key, :value) in times.entries)
        if (value > (_askedByTwoParts[key] ?? 1)) key: value,
    }, isEmpty);
  });
}
