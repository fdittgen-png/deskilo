// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till as the app wires it asks the signing service after a close only where the law of the business's country asks
// for signed sales: a till in France closes with no call, one in Germany sweeps what a sale left open, also after its
// signing was switched off. A business the app has not read, could not read, or that is not the one of the till, is
// swept: an open transaction nobody cancels is worse than one call too many.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart' show tseFunction;
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _session = '00000000-0000-4000-8000-000000000701';

/// The business [id] of [country], its German signing off unless [signing].
Workspace _business(String country, {String id = _ws, bool signing = false}) => Workspace(
  id: id,
  name: 'Hof',
  countryCode: country,
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'X',
  featureFlags: {WorkspaceFeature.counterTseDe.name: signing},
);

/// Closes a session at the till the app wires for [business], and answers what the signing service was asked. The close
/// itself is always answered; [sweepStatus] is how the signing service answers.
Future<List<Object?>> _askedAfterClose(FutureOr<Workspace?> Function() business, {bool read = true, int sweepStatus = 200}) async {
  final asked = <Object?>[];
  final client = SupabaseClient(
    'https://dev.invalid',
    'test-public-key',
    httpClient: MockClient((r) async {
      final signing = r.url.path.endsWith('/functions/v1/$tseFunction');
      if (signing) asked.add(jsonDecode(r.body));
      final body = signing
          ? {'swept': 0}
          : {
              'session_id': _session,
              'expected_minor': '0',
              'counted_minor': '0',
              'difference_minor': '0',
              'banked_minor': '0',
              'unresolved_card_minor': '0',
            };
      return http.Response(jsonEncode(body), signing ? sweepStatus : 200, headers: {'content-type': 'application/json'}, request: r);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      tillDrawerPortFromApp,
      selectedWorkspaceClientProvider.overrideWithValue(client),
      currentWorkspaceProvider.overrideWith((ref) async => business()),
    ],
  );
  addTearDown(container.dispose);
  final shown = container.listen(currentWorkspaceProvider, (_, _) {});
  addTearDown(shown.close);
  if (read) await pumpEventQueue();
  final closed = await container
      .read(tillDrawerPortProvider)
      .closeSession(
        _ws,
        requestId: '00000000-0000-4000-8000-000000000902',
        sessionId: _session,
        count: const DrawerCount(countedMinor: 0, bankedMinor: 0),
      );
  expect(closed.sessionId, _session, reason: 'the close is answered whatever the signing service does');
  // The sweep is sent beside the close, on a thread of its own that takes the calls in their order: once a later call is
  // answered, a sweep would have been asked before it, on a slow machine too.
  await client.functions.invoke('after-the-close', body: const <String, Object?>{});
  return asked;
}

/// The one sweep of the till's business.
const _oneSweep = [
  {'workspace_id': _ws, 'sweep': <String, Object?>{}},
];

void main() {
  test('a till in France closes with no call to the signing service', () async {
    expect(await _askedAfterClose(() => _business('FR')), isEmpty);
  });

  test('a German till with signing on sweeps after its close, what was left over included', () async {
    expect(await _askedAfterClose(() => _business('DE', signing: true)), _oneSweep);
  });

  test('a German till whose signing was switched off still sweeps what was left over', () async {
    expect(await _askedAfterClose(() => _business('DE')), _oneSweep);
  });

  test('a signing service that fails does not hold up the close, and the next close asks again', () async {
    expect(await _askedAfterClose(() => _business('DE', signing: true), sweepStatus: 503), _oneSweep);
    expect(await _askedAfterClose(() => _business('DE', signing: true)), _oneSweep);
  });

  test('a business not read, not readable, or without a country is swept', () async {
    expect(await _askedAfterClose(() => Completer<Workspace?>().future, read: false), _oneSweep, reason: 'still being read');
    expect(await _askedAfterClose(() => throw StateError('offline')), _oneSweep, reason: 'could not be read');
    expect(await _askedAfterClose(() => null), _oneSweep, reason: 'no business answered');
    expect(await _askedAfterClose(() => _business('')), _oneSweep, reason: 'no country known');
  });

  test('the country of another business than the one of the till decides nothing', () async {
    expect(await _askedAfterClose(() => _business('FR', id: 'another')), _oneSweep);
  });
}
