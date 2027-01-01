// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page in front of the made-up businesses asks the server: what it shows, and a visit.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'look_scenario.dart';

/// What the page in front of the businesses asks the server.
abstract interface class LookDoor {
  /// The scenarios this server shows.
  Future<LookOffer> offer();

  /// Begins a visit: its id, and when it ends.
  Future<({String id, DateTime endsAt})> enter();
}

/// What the server of somebody who is signed in shows, asked by themself.
class LookPlaces {
  const LookPlaces(this._client);

  final SupabaseClient _client;

  Future<LookOffer> offer() async => LookOffer.fromJson(await _client.rpc<Object?>('look_scenarios_v1'));
}

/// The door of the server the app talks to.
class SupabaseLookDoor implements LookDoor {
  const SupabaseLookDoor(this._client);

  final SupabaseClient Function() _client;

  Future<T> _ask<T>(Future<T> Function(SupabaseClient client) what) async {
    final client = _client();
    try {
      return await what(client);
    } finally {
      await client.dispose();
    }
  }

  @override
  Future<LookOffer> offer() => _ask((c) async => LookOffer.fromJson(await c.rpc<Object?>('look_scenarios_v1')));

  @override
  Future<({String id, DateTime endsAt})> enter() => _ask((c) async {
    final visit = await c.rpc<Map<String, Object?>>('look_enter_v1');
    return (id: visit['visit']! as String, endsAt: DateTime.parse(visit['ends_at']! as String));
  });
}
