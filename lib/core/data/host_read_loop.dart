// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3 -- how one host's page is read into a composition (#2553 C2-C4, first written in My reservations'
// composer): through the bounded reads, with the host's timeout; a failure is traced and placed in the host's slot
// beside the others; an answer is placed only while the view is still the one it was asked for (the same build, the
// same account) and once the first slots are on screen. Every list of a person's composed across hosts reads this way.
import 'dart:async';

import '../backend/bounded_reads.dart';
import '../trace/trace_logger.dart';
import 'host_composition.dart';

/// The view a read places its answer in: whether a read of [generation] may still change it, the build it waits for,
/// and its composition now.
abstract interface class HostView<S extends HostSource, T extends HostRow, C> {
  bool current(int generation);
  Future<void> get built;
  HostComposition<S, T, C>? get shown;
  set shown(HostComposition<S, T, C>? composition);
}

/// A view made of its owner's own functions (a notifier passes closures over its protected state).
class HostViewOf<S extends HostSource, T extends HostRow, C> implements HostView<S, T, C> {
  HostViewOf({required this._current, required this._built, required this._read, required this._write});

  final bool Function(int generation) _current;
  final Future<void> Function() _built;
  final HostComposition<S, T, C>? Function() _read;
  final void Function(HostComposition<S, T, C> composition) _write;

  @override
  bool current(int generation) => _current(generation);

  @override
  Future<void> get built => _built();

  @override
  HostComposition<S, T, C>? get shown => _read();

  @override
  set shown(HostComposition<S, T, C>? composition) {
    if (composition != null) _write(composition);
  }
}

/// The reads of one composition's hosts.
class HostReadLoop<S extends HostSource, T extends HostRow, C> {
  HostReadLoop({required this.reads, required this.timeout, required this.area, required this.view});

  final BoundedReads reads;
  final Duration timeout;

  /// The trace area a host that did not answer is told under.
  final String area;
  final HostView<S, T, C> view;

  /// [source]'s page through [page], placed in its slot as its first page or a further one ([first]).
  Future<void> read(int generation, S source, Future<HostPage<T, C>> Function() page, {required bool first}) async {
    HostPage<T, C>? answer;
    Object? failure;
    try {
      answer = await reads.run(() => page().timeout(timeout));
    } on Object catch (e, st) {
      failure = e;
      TraceLogger.instance.warn(area, 'a host of a personal list did not answer', error: e, stackTrace: st);
    }
    if (!view.current(generation)) return;
    // The first slots are emitted by the build; a page may come before them. A failed build has nothing to place the
    // answer in.
    try {
      await view.built;
    } on Object {
      // trace-exempt: the build's own failure is the view's state.
      return;
    }
    if (!view.current(generation)) return;
    final composition = view.shown;
    if (composition == null) return;
    view.shown = composition.answered(source, page: answer, failure: failure, first: first);
  }

  /// The next page of every host that has one, or of host [only], each through [next] from its cursor; the pages
  /// already read stay on screen while they come.
  void loadMore(int generation, Future<HostPage<T, C>> Function(S source, C cursor) next, {String? only}) {
    final composition = view.shown;
    if (composition == null) return;
    final (asking, asks) = composition.askingMore(only: only);
    if (asks.isEmpty) return;
    view.shown = asking;
    for (final (source, cursor) in asks) {
      unawaited(read(generation, source, () => next(source, cursor), first: false));
    }
  }

  /// The first page of the failed host [installationId] again, through [first]; the other hosts' rows stay.
  void retry(int generation, String installationId, Future<HostPage<T, C>> Function(S source) first) {
    final composition = view.shown;
    final slot = composition?.slotOf(installationId);
    if (composition == null || slot == null || slot.state != HostSlotState.failed) return;
    view.shown = composition.replacing(HostSlot.refreshing(slot));
    unawaited(read(generation, slot.source, () => first(slot.source), first: true));
  }
}
