// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of What needs you while a list or the menu's count holds them. Each source holds its own figure, and the
// figures asked for together go out as one read: the opening of a page is one request, and so is a change that touches
// several sources. A change reads only the sources it touched; the others keep what they have.
import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/own_writes.dart';
import '../../../core/failure/app_failure.dart' show Refusal;
import '../../../core/time/clock.dart';
import '../domain/waiting_figures.dart';
import 'attention_changes.dart';
import 'workspace_providers.dart' show onAccountChange;

/// How long a figure that is read again waits for others: one save arrives as several changes, and they are one request.
@visibleForTesting
const waitingFiguresTogether = Duration(milliseconds: 250);

/// Who gives the figures of the open business. lib/app gives the server's; until then each source reads its own list.
final waitingFiguresProvider = Provider<WaitingFigures>((ref) => const NoWaitingFigures());

/// The ids of the sources that read their own list now although the server gives figures. Given by lib/app; none until then.
final sourcesReadByListProvider = Provider<Set<String>>((ref) => const {});

/// The writes of this app that touch each source, by the source's id: the functions and tables they name. Given by lib/app,
/// which knows the features; none until then.
final attentionWritesProvider = Provider<Map<String, Set<String>>>((ref) => const {});

/// The figure of one source in one business, or null when the server gives none, so that the source reads its own list.
///
/// It is read again when a table that touches the source changes and when this app wrote something that does. One attempt, so
/// that a failure is said at once with Try again.
final waitingFigureProvider = FutureProvider.autoDispose
    .family<WaitingFigure?, ({String workspaceId, String source})>((ref, key) async {
      final reader = ref.watch(_readerProvider(key.workspaceId));
      // Heard from before the read goes out: a change that comes while it is under way is not in its answer.
      hearChangesOf(ref, key.source);
      final answer = await reader.ask(key.source);
      if (answer == null) return null;
      if (answer.failed.contains(key.source)) {
        throw Refusal(message: 'the server read no figure of ${key.source}');
      }
      return answer.figures[key.source] ?? WaitingFigure.none;
    }, retry: (_, _) => null, name: 'waitingFigureProvider');

/// The figure of [key] for a source whose things lapse at their time: where the first of them has lapsed since the figure was
/// asked for, it is asked for once more, because the server counts only what still stands. Called when the lines are made.
Future<WaitingFigure?> standingWaitingFigure(Ref ref, ({String workspaceId, String source}) key) async {
  final figure = await ref.watch(waitingFigureProvider(key).future);
  final until = figure?.due;
  if (until == null || !ref.mounted || until.isAfter(ref.read(realClockProvider).now())) return figure;
  final asked = ref.read(_readerProvider(key.workspaceId)).askedAt(key.source);
  // Asked for after that time, it is the answer, also where the clock of the device is ahead of the server's.
  if (asked == null || !asked.isBefore(until)) return figure;
  ref.invalidate(waitingFigureProvider(key));
  return ref.read(waitingFigureProvider(key).future);
}

/// Has the provider of [ref] read [source] again after each change that touches it.
void hearChangesOf(Ref ref, String source) {
  for (final table in attentionTables) {
    if (!sourcesTouchedBy(ref, table).contains(source)) continue;
    ref.listen(attentionChangeProvider(table), (_, _) => ref.invalidateSelf());
  }
  final writes = ref.watch(attentionWritesProvider)[source];
  if (writes == null) return;
  final heard = ref.watch(ownWritesProvider).listen((name) {
    if (writes.contains(name)) ref.invalidateSelf();
  });
  ref.onDispose(heard.cancel);
}

/// The reader the sources of one business ask, as long as one of them holds a figure. Another account has a reader of its own,
/// and with it every figure is asked for again: what one person may see says nothing of the next.
final _readerProvider = Provider.autoDispose.family<_Reader, String>((ref, workspaceId) {
  final reader = _Reader(ref.watch(waitingFiguresProvider), workspaceId, () => ref.read(realClockProvider).now());
  onAccountChange(ref, ref.invalidateSelf);
  ref.onDispose(reader.close);
  return reader;
});

/// Gathers the sources that ask together into one read.
class _Reader {
  _Reader(this._figures, this._workspaceId, this._now);

  final WaitingFigures _figures;
  final String _workspaceId;
  final DateTime Function() _now;

  /// The sources that have asked before, with the last time they did: they ask again because something changed.
  final _asked = <String, DateTime>{};

  /// When [source] last asked; null where it has not.
  DateTime? askedAt(String source) => _asked[source];

  /// The read to come: who is in it, and the answer they wait for.
  ({Set<String> sources, Completer<WaitingAnswer?> answer})? _next;
  Timer? _timer;

  /// The answer of the next read, which [source] is part of. The first figures of a page go out at once; one that is read
  /// again waits [waitingFiguresTogether] for the others of the same change.
  Future<WaitingAnswer?> ask(String source) {
    final again = _asked.containsKey(source);
    _asked[source] = _now();
    if (_next == null) {
      _next = (sources: {}, answer: Completer());
      _timer = Timer(again ? waitingFiguresTogether : Duration.zero, _send);
    }
    _next!.sources.add(source);
    return _next!.answer.future;
  }

  /// Sends the read that was gathered.
  void _send() {
    final (:sources, :answer) = _next!;
    _next = null;
    answer.complete(_figures.read(_workspaceId, sources));
  }

  /// Sends nothing any more: nobody holds a figure of this business.
  void close() => _timer?.cancel();
}
