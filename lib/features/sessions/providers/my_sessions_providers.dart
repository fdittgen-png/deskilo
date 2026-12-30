// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3 -- the person's sessions composed across every host their account names, as their place bookings are:
// the same host read loop (core/data/host_read_loop.dart), and the hosts, limits and verified clients the personal home
// gives it -- Me wires them (`mySessionsFromMe`), so this feature reads nothing of another's. Unwired, there is no host
// to read: no sessions, never a guess. A host that fails or is not reachable keeps its own state beside the others;
// another account never sees what was read for this one.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/bounded_reads.dart';
import '../../../core/backend/context_clients.dart' show ResolvedWorkspaceHost;
import '../../../core/data/host_business_dates.dart';
import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import '../../../core/data/host_read_loop.dart';
import '../../../core/data/host_read_rpc.dart';
import '../../../core/lifecycle/app_foreground.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/session/session_source.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../application/session_booking_commands.dart';
import '../data/host_my_sessions_repository.dart';
import '../data/host_session_booking.dart';
import '../domain/my_sessions.dart';
import '../domain/session_booking.dart' show SessionBookingPort;
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// The hosts the person's sessions are read from; none until Me names its account's.
final mySessionsSourcesProvider = FutureProvider<List<PersonalSource>>((ref) async => const [], name: 'mySessionsSourcesProvider');

/// The personal home's limits of a read; Me gives them (they are read only when there is a host).
final mySessionsLimitsProvider = FutureProvider<PersonalReadLimits>(
  (ref) => Future.error(const HostReadRefused(HostReadFailure.noContext)),
  name: 'mySessionsLimitsProvider',
);

/// The verified client of a source; Me gives the personal home's resolver.
final mySessionsHostProvider = Provider<Future<ResolvedWorkspaceHost> Function(PersonalSource source)>(
  (ref) => (source) => Future.error(const HostReadRefused(HostReadFailure.hostUnavailable)),
);

/// Where the person's sessions are read from; the Demo puts its own in its scope.
final mySessionsRepositoryProvider = Provider<MySessionsRepository>(
  (ref) => HostMySessionsRepository(hostOf: (source) => ref.read(mySessionsHostProvider)(source)),
);

/// #3634 -- the booking port of one host the person's account names (its own verified client); the Demo puts its own.
final mySessionBookingPortProvider = Provider.family<SessionBookingPort, PersonalSource>(
  (ref, source) => HostSessionBooking(source, (s) => ref.read(mySessionsHostProvider)(s)),
);

/// #3634 -- taking an offered place and giving a place back from Me, on the place's own host, with the booking page's
/// recovery after a lost answer (one request id per intent until the server answers).
final mySessionCommandsProvider = Provider.family<SessionBookingCommands, PersonalSource>(
  (ref, source) => SessionBookingCommands(ref.watch(mySessionBookingPortProvider(source))),
);

/// The composition of one window of the person's sessions: every source's first page read through the bounded reads,
/// each slot shown as soon as its host answers; [MySessionsComposer.loadMore] and [MySessionsComposer.retry] per host.
final mySessionsComposerProvider =
    AsyncNotifierProvider.family<MySessionsComposer, MySessionsComposition, HostQuery>(
      MySessionsComposer.new,
      retry: personalReadRetry,
      name: 'mySessionsComposerProvider',
    );

/// The person's sessions as a list of rows shows them, null while there is nothing to show. What a read without a
/// connection keeps from before is shown only to the account it was composed for.
final shownMySessionsProvider = Provider.autoDispose.family<MySessionsComposition?, HostQuery>((ref, query) {
  final kept = ref.watch(mySessionsComposerProvider(query)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
  return kept?.principal == ref.watch(sessionStateProvider.select((s) => s.value)) ? kept : null;
});

class MySessionsComposer extends AsyncNotifier<MySessionsComposition> {
  MySessionsComposer(this.query);

  final HostQuery query;
  int _generation = 0;
  String? _principal;

  /// Whether the window was read while the app was being filmed.
  bool _filmed = false;
  HostReadLoop<PersonalSource, MySessionItem, HostCursor>? _loop;

  @override
  Future<MySessionsComposition> build() async {
    final generation = ++_generation;
    final principal = ref.watch(sessionStateProvider.select((s) => s.value));
    final filming = ref.watch(recordingPrivacyProvider);
    // What this window showed before, only for the same account and with the same names: true ones never stand in for
    // what a filmed page still reads.
    final shown = state.value;
    final carried = shown != null && shown.principal == principal && filming == _filmed ? shown : null;
    _filmed = filming;
    ref.watch(datedBusinessesProvider); // a business on another date answers for other days
    final sources = await ref.watch(mySessionsSourcesProvider.future);
    if (sources.isEmpty) return MySessionsComposition(const [], direction: query.direction, principal: principal);
    final limits = await ref.watch(mySessionsLimitsProvider.future);
    final reads = BoundedReads(limits.concurrency);
    ref.onDispose(reads.close);
    if (!ref.read(appForegroundProvider)) reads.pause();
    ref.listen<bool>(appForegroundProvider, (_, foreground) => foreground ? reads.resume() : reads.pause());
    _principal = principal;
    final loop = _loop = HostReadLoop(
      reads: reads,
      timeout: limits.timeout,
      area: 'sessions',
      view: HostViewOf(
        current: _current,
        built: () => future,
        read: () => state.value,
        write: (composition) => state = AsyncData(composition),
      ),
    );
    for (final source in sources) {
      unawaited(loop.read(generation, source, () => _shown(_page(source, query)), first: true));
    }
    return MySessionsComposition(
      List.unmodifiable([
        for (final source in sources)
          carried?.slotOf(source.installationId)?.carriedTo(source) ?? HostSlot.reading(source),
      ]),
      direction: query.direction,
      principal: principal,
    );
  }

  /// One page of [source], each business for the days around its own today.
  Future<MySessionsPage> _page(PersonalSource source, HostQuery asked) {
    final repository = ref.read(mySessionsRepositoryProvider);
    return pageByBusinessDates<MySessionItem, MySessionsPage>(
      source: source, query: asked, real: ref.read(realClockProvider), dated: ref.read(datedBusinessesProvider),
      read: (query) => repository.page(source, query),
      withItems: (page, items) => MySessionsPage(items: items, next: page.next, hasMore: page.hasMore, zones: page.zones),
    );
  }

  /// [read] as Me shows it: the host's own words, and while the app is being filmed with invented practitioners.
  Future<MySessionsPage> _shown(Future<MySessionsPage> read) async {
    final filmed = _filmed;
    final page = await read;
    if (!filmed) return page;
    final keys = await practitionerKeysOf(ref, {for (final s in page.items) s.workspaceId});
    return MySessionsPage(
      items: [for (final s in page.items) recordingMySession(s, keys[s.workspaceId] ?? noPractitionerKeys)],
      next: page.next,
      hasMore: page.hasMore,
      zones: page.zones,
    );
  }

  bool _current(int generation) =>
      ref.mounted && generation == _generation && ref.read(sessionStateProvider).value == _principal;

  /// The next page of every host that has one, or of host [only].
  void loadMore({String? only}) {
    _loop?.loadMore(_generation, (source, cursor) => _shown(_page(source, query.continuedAfter(cursor))), only: only);
  }

  /// The first page of the failed host [installationId] again; the other hosts' sessions stay.
  void retry(String installationId) {
    _loop?.retry(_generation, installationId, (source) => _shown(_page(source, query)));
  }
}
