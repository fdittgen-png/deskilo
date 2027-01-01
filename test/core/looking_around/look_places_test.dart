// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: who is signed in reads the examples with their own sign-in, never through the door of the visitors, whose places it
// would take.
import 'dart:convert';

import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/looking_around/data/look_door.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'look_samples.dart';

class _ShutDoor implements LookDoor {
  @override
  Future<LookOffer> offer() => throw StateError('the door is for visitors');

  @override
  Future<({String id, DateTime endsAt})> enter() => throw StateError('nobody goes in');
}

void main() {
  test('the list comes over the person\'s own client, and says nothing of a visitor', () async {
    final asked = <http.Request>[];
    final client = SupabaseClient(
      'https://server.example',
      'public-key',
      httpClient: MockClient((request) async {
        asked.add(request);
        return http.Response(jsonEncode(sampleOffer()), 200, request: request, headers: const {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final person = ProviderContainer(
      overrides: [personalClientProvider.overrideWithValue(client), lookDoorProvider.overrideWithValue(_ShutDoor())],
    );
    addTearDown(person.dispose);
    final kept = person.listen(lookPlacesProvider, (_, _) {});
    addTearDown(kept.close);
    final offer = await person.read(lookPlacesProvider.future);
    expect(offer.scenarios.single.businesses.map((b) => b.name), ['Mill', 'Forge']);
    expect(asked.single.url.path, '/rest/v1/rpc/look_scenarios_v1');
    expect(asked.single.headers, isNot(contains(lookHeader)));
  });
}
