// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The visit that goes on, if any. It lives above the app it shows, in the container of the person's own app, which the visit leaves as
// it is: whoever is signed in stays signed in, and the visit never acts for them.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../backend/context_client_providers.dart';
import '../backend/data/installation_public_key.dart';
import '../time/clock.dart' show realClockProvider;
import 'data/look_client.dart';
import 'data/look_door.dart';
import 'data/look_scenario.dart';
import 'data/look_visit.dart';
import 'look_tab.dart';

/// Where the server of this app is, and the key everybody may know; null while that is not known.
final lookServerProvider = Provider<({String server, String publicKey})?>(
  (ref) => installationPublicEndpoint(ref.watch(personalClientProvider)),
);

/// The way a visitor's calls leave.
final lookTransportProvider = Provider<http.Client Function()>((ref) => http.Client.new);

/// Who asks at the door.
@visibleForTesting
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
final lookOfferProvider = FutureProvider.autoDispose<LookOffer>((ref) => ref.watch(lookDoorProvider).offer(), name: 'lookOfferProvider');

/// The same scenarios for somebody who is signed in, among their places: asked with their own sign-in, which takes no place from the
/// visitors. The Demo and a visit show none.
final lookPlacesProvider = FutureProvider.autoDispose<LookOffer>(
  (ref) => LookPlaces(ref.watch(personalClientProvider)).offer(),
  name: 'lookPlacesProvider',
);

/// The visit that goes on; null: the app is the person's own.
final lookVisitProvider = NotifierProvider<LookVisits, LookVisit?>(LookVisits.new);

/// Begins, moves and ends a visit.
@visibleForTesting
class LookVisits extends Notifier<LookVisit?> {
  @override
  LookVisit? build() => LookVisit.fromTab(readLookTab(), ref.read(realClockProvider).now());

  /// Begins a visit at [business] of [scenario], with [sight]; leaving it leads back to [from]. Where [still] says no by the time the
  /// server answers, whoever asked has gone elsewhere, and nothing takes their page away.
  Future<void> enter(
    LookScenario scenario,
    LookBusiness business,
    LookSight sight, {
    LookFrom from = LookFrom.page,
    bool Function()? still,
  }) async {
    final begun = await ref.read(lookDoorProvider).enter();
    if (!ref.mounted || !(still?.call() ?? true)) return;
    _keep(LookVisit(id: begun.id, endsAt: begun.endsAt, scenario: scenario, business: business, sight: sight, from: from));
  }

  /// Goes on at another [business], or with another [sight], without leaving.
  void look({LookBusiness? business, LookSight? sight}) {
    final now = state;
    if (now == null) return;
    _keep(now.at(business ?? now.business, sight: sight));
  }

  /// Begins again where a visit ended, unless it was left meanwhile.
  Future<void> again() async {
    final before = state;
    if (before == null) return;
    await enter(before.scenario, before.business, before.sight, from: before.from, still: () => identical(state, before));
  }

  /// The server says that the visit [id] goes no further.
  void ended(String id, LookEnd why) {
    final now = state;
    if (now == null || now.id != id || now.ended != null) return;
    _keep(now.endedBy(why));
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
