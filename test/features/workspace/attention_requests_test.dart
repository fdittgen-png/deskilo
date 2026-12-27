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

/// How many requests one opening of every source takes.
const _requests = 45;

/// A server that has nothing waiting and notes every request. It holds its
/// answers until [answerNext] hands them out, so no two arrive together.
class _Server {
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
    httpClient: MockClient((request) async {
      asked.add('${request.method} ${request.url.path}?${request.url.query} ${request.body}');
      final turn = Completer<void>();
      _held.add(turn);
      await turn.future;
      final identity = request.url.path.endsWith('/installation_identity');
      return http.Response(
        jsonEncode(identity ? {'installation_id': 'inst-1'} : const <Object?>[]),
        200,
        headers: {'content-type': 'application/json', ...contentRange(0)},
        request: request,
      );
    }),
  );
}

void main() {
  test('opening What needs you sends no request a second time, whatever the '
      'source', () async {
    final server = _Server();
    final container = ProviderContainer(
      // A read this server cannot answer is not tried again: that would be a
      // second request for another reason.
      retry: (_, _) => null,
      overrides: [
        ...attentionFromFeatures,
        authRepositoryProvider.overrideWithValue(FakeAuthRepository.signedIn()),
        clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))),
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
    expect(server.asked, hasLength(_requests), reason: 'the requests of one opening');
    final payments = times.keys.where((r) => r.contains('payment_intents')).toList();
    expect(payments, hasLength(1), reason: 'the reversed payments are read, and by one request');
    expect(
      payments.single,
      allOf(contains('status=eq.reversed'), contains('reversal_reviewed_at=is.null')),
      reason: 'the server selects them, not the app among all payments',
    );
    expect({
      for (final MapEntry(:key, :value) in times.entries)
        if (value > (_askedByTwoParts[key] ?? 1)) key: value,
    }, isEmpty);
  });
}
