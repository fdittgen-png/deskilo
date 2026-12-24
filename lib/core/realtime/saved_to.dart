// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one way to refresh after an own write. A save names the tables it
// wrote; the registry every feature contributes to says which reads show
// them, the same registry the change feed reads. No page lists by hand what
// to read again, and nothing is written to a page before the server answered.
import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'realtime_wiring.dart';

/// How long a form stays open for the reads behind it. After that the form
/// closes, and the page shows that it is still reading.
@visibleForTesting
const savedReadsWait = Duration(seconds: 2);

/// Repeats every read the registry names for [tables], which this app has just
/// written, and ends when the ones somebody is looking at have answered: with
/// the new value, or with a failure the page shows. It never throws, and a read
/// nobody looks at is not waited for; it is read when its page opens.
Future<void> savedTo(WidgetRef ref, Iterable<String> tables) =>
    _readAgain(ProviderScope.containerOf(ref.context, listen: false), tables);

/// The tables a form writes, taken from its [WidgetRef] while the form is still
/// there: the page may be left before the server has answered.
class SavedTables {
  /// What the form behind [ref] writes.
  SavedTables(WidgetRef ref, this.tables) : _container = ProviderScope.containerOf(ref.context, listen: false);

  /// The tables, by their names on the server.
  final List<String> tables;
  final ProviderContainer _container;

  /// As [savedTo], and it ends after [savedReadsWait] at the latest.
  Future<void> readAgain() => refresh().timeout(savedReadsWait, onTimeout: () {});

  /// As [savedTo], for whoever does not wait for a form to close.
  Future<void> refresh() => _readAgain(_container, tables);
}

Future<void> _readAgain(ProviderContainer container, Iterable<String> tables) {
  final lookup = container.read(invalidationLookupProvider);
  final named = {for (final table in tables) ...lookup(table).providers};
  final reads = {
    for (final provider in named)
      ...switch (provider) {
        final Family family => [for (final r in container.allProviders(family: family)) r.provider],
        final ProviderBase<Object?> one => [if (container.exists(one)) one],
      },
  };
  final running = _running[container] ??= _RunningReads(container);
  reads.forEach(running.follow);
  named.forEach(container.invalidate);
  return running.ended(reads);
}

/// The reads in flight after a save, one record for each container: a second
/// save during the read of the first waits for the same reads.
final _running = Expando<_RunningReads>('reads after a save');

/// Which reads are in flight. It listens weakly, so it neither starts a read
/// nobody looks at nor keeps one alive: a read that says it is loading is one
/// a page asked for.
class _RunningReads {
  _RunningReads(this._container);

  final ProviderContainer _container;
  final _followed = <ProviderBase<Object?>, ProviderSubscription<Object?>>{};
  final _loading = <ProviderBase<Object?>>{};
  final _waiting = <({Set<ProviderBase<Object?>> reads, Completer<void> done})>[];

  /// Hears from now on when [read] starts and ends.
  void follow(ProviderBase<Object?> read) {
    // a read closed with its page and opened again is a new one
    if (_followed[read]?.closed ?? false) {
      _followed.remove(read);
      _loading.remove(read);
    }
    _followed.putIfAbsent(
      read,
      () => _container.listen<Object?>(
        read,
        (_, next) => _heard(read, loading: next is AsyncValue && next.isLoading && !next.retrying),
        weak: true,
        onError: (_, _) => _heard(read, loading: false),
      ),
    );
  }

  /// Ends when none of [reads] is in flight any more.
  Future<void> ended(Set<ProviderBase<Object?>> reads) async {
    // the reads somebody looks at start with the next refresh of the container
    await _container.pump();
    if (!reads.any(_loading.contains)) return _forget();
    final done = Completer<void>();
    _waiting.add((reads: reads, done: done));
    return done.future;
  }

  /// Notes what [read] said, and lets go whoever waited for it alone.
  void _heard(ProviderBase<Object?> read, {required bool loading}) {
    if (loading) {
      _loading.add(read);
      return;
    }
    if (!_loading.remove(read)) return;
    _waiting.removeWhere((w) {
      if (w.reads.any(_loading.contains)) return false;
      w.done.complete();
      return true;
    });
    scheduleMicrotask(_forget);
  }

  /// Stops listening once nobody waits.
  void _forget() {
    if (_loading.isNotEmpty || _waiting.isNotEmpty) return;
    for (final sub in _followed.values) {
      sub.close();
    }
    _followed.clear();
  }
}
