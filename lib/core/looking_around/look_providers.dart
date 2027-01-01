// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The visit that goes on, if any. It lives above the app it shows, in the container of the person's own app, which the visit leaves as
// it is: whoever is signed in stays signed in, and the visit never acts for them.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../backend/context_client_providers.dart';
import '../backend/data/installation_public_key.dart';
import '../time/clock.dart' show realClockProvider;
import 'look_client.dart';
import 'look_scenario.dart';
import 'look_tab.dart';
import 'look_visit.dart';

/// What the page in front of the businesses asks the server.
abstract interface class LookDoor {
  /// The scenarios this server shows.
  Future<LookOffer> offer();

  /// Begins a visit: its id, and when it ends.
  Future<({String id, DateTime endsAt})> enter();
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

/// Where the server of this app is, and the key everybody may know; null while that is not known.
final lookServerProvider = Provider<({String server, String publicKey})?>(
  (ref) => installationPublicEndpoint(ref.watch(personalClientProvider)),
);

/// The way a visitor's calls leave.
final lookTransportProvider = Provider<http.Client Function()>((ref) => http.Client.new);

final lookDoorProvider = Provider<LookDoor>(
  (ref) => SupabaseLookDoor(() {
    final server = ref.read(lookServerProvider);
    if (server == null) throw StateError('no server to look at');
    return lookDoorClient(origin: server.server, publicKey: server.publicKey, transport: ref.read(lookTransportProvider)());
  }),
);

/// Whether this app is the one a visitor sees: set in the container of a visit, false in the person's own.
final lookingAroundProvider = Provider<bool>((ref) => false);

/// The scenarios this server shows, read when its page opens.
final lookOfferProvider = FutureProvider.autoDispose<LookOffer>((ref) => ref.watch(lookDoorProvider).offer());

/// The visit that goes on; null: the app is the person's own.
final lookVisitProvider = NotifierProvider<LookVisits, LookVisit?>(LookVisits.new);

/// Begins, moves and ends a visit.
class LookVisits extends Notifier<LookVisit?> {
  @override
  LookVisit? build() => LookVisit.fromTab(readLookTab(), ref.read(realClockProvider).now());

  /// Begins a visit at [business] of [scenario], with [sight].
  Future<void> enter(LookScenario scenario, LookBusiness business, LookSight sight) async {
    final begun = await ref.read(lookDoorProvider).enter();
    if (!ref.mounted) return;
    _keep(LookVisit(id: begun.id, endsAt: begun.endsAt, scenario: scenario, business: business, sight: sight));
  }

  /// Goes on at another [business], or with another [sight], without leaving.
  void look({LookBusiness? business, LookSight? sight}) {
    final now = state;
    if (now == null) return;
    _keep(now.at(business ?? now.business, sight: sight));
  }

  /// Begins again where a visit ended.
  Future<void> again() async {
    final before = state;
    if (before != null) await enter(before.scenario, before.business, before.sight);
  }

  /// The server says that the visit [id] goes no further.
  void ended(String id, LookEnd why) {
    final now = state;
    if (now == null || now.id != id || now.ended != null) return;
    writeLookTab(null);
    state = now.endedBy(why);
  }

  /// Back to the app as it was.
  void leave() {
    writeLookTab(null);
    state = null;
  }

  void _keep(LookVisit visit) {
    writeLookTab(visit.toTab());
    state = visit;
  }
}
