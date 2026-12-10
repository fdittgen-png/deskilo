// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3 -- the person's sessions composed across every host their account names, as their place bookings are:
// the same sources, the same limits and the same host read loop (core/data/host_read_loop.dart). A host that fails or
// is not reachable keeps its own state beside the others; another account never sees what was read for this one.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/bounded_reads.dart';
import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import '../../../core/data/host_read_loop.dart';
import '../../../core/lifecycle/app_foreground.dart';
import '../../../core/session/session_source.dart';
import '../../reservations/data/host_my_reservations_repository.dart' show myReservationsRetry;
import '../../reservations/domain/my_reservations.dart' show MyReservationsSource;
import '../../reservations/providers/my_reservations_providers.dart' show myReservationsLimitsProvider, personalHostOf;
import '../../reservations/providers/reservation_providers.dart' show myReservationsSourcesProvider;
import '../data/host_my_sessions_repository.dart';
import '../domain/my_sessions.dart';

/// Where the person's sessions are read from; the Demo puts its own in its scope.
final mySessionsRepositoryProvider = Provider<MySessionsRepository>(
  (ref) => HostMySessionsRepository(hostOf: (source) => personalHostOf(ref, source)),
);

/// The composition of one window of the person's sessions: every source's first page read through the bounded reads,
/// each slot shown as soon as its host answers; [MySessionsComposer.loadMore] and [MySessionsComposer.retry] per host.
final mySessionsComposerProvider =
    AsyncNotifierProvider.family<MySessionsComposer, MySessionsComposition, HostQuery>(
      MySessionsComposer.new,
      retry: myReservationsRetry,
    );

class MySessionsComposer extends AsyncNotifier<MySessionsComposition> {
  MySessionsComposer(this.query);

  final HostQuery query;
  int _generation = 0;
  String? _principal;
  HostReadLoop<MyReservationsSource, MySessionItem, HostCursor>? _loop;

  @override
  Future<MySessionsComposition> build() async {
    final generation = ++_generation;
    final principal = ref.watch(sessionStateProvider.select((s) => s.value));
    // What this window showed before, only for the same account.
    final shown = state.value;
    final carried = shown != null && shown.principal == principal ? shown : null;
    final limitsAnswer = ref.watch(myReservationsLimitsProvider.future);
    final sourcesAnswer = ref.watch(myReservationsSourcesProvider.future)..ignore();
    final limits = await limitsAnswer;
    final sources = await sourcesAnswer;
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
    final repository = ref.read(mySessionsRepositoryProvider);
    for (final source in sources) {
      unawaited(loop.read(generation, source, () => repository.page(source, query), first: true));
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

  bool _current(int generation) =>
      ref.mounted && generation == _generation && ref.read(sessionStateProvider).value == _principal;

  /// The next page of every host that has one, or of host [only].
  void loadMore({String? only}) {
    final repository = ref.read(mySessionsRepositoryProvider);
    _loop?.loadMore(_generation, (source, cursor) => repository.page(source, query.continuedAfter(cursor)), only: only);
  }

  /// The first page of the failed host [installationId] again; the other hosts' sessions stay.
  void retry(String installationId) {
    final repository = ref.read(mySessionsRepositoryProvider);
    _loop?.retry(_generation, installationId, (source) => repository.page(source, query));
  }
}
