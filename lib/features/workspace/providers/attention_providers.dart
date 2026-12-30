// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — the decision surface's data, from the providers that already
// compute each signal.
//
// `docs/ux/DECISION_SURFACE.md` inventoried every candidate. The rule it
// applies is the whole design:
//
//   A line appears here only when a person must decide or act. A number
//   nobody can act on is information, and information belongs to the
//   screen that owns it.
//
// The lines come from sources (attention_sources.dart): each feature that
// owns a kind of work reads it where its own screen does, and lib/app hands
// the sources in. This file only composes them: asks each one the person may
// see, keeps the others when one fails, says each thing once, and ranks the
// result by `domain/attention.dart`, so the ORDER can be argued with in a
// unit test rather than read off a screen.
import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/attention.dart';
import '../domain/workspace_feature.dart';
import 'attention_changes.dart';
import 'attention_sources.dart';
import 'waiting_figures.dart';
import 'workspace_providers.dart';

part 'attention_providers.g.dart';

/// The end of the frame that is being drawn, so that what the page on it reads is on its way first. lib/app gives the app's
/// frames; without them there is nothing to wait for.
final pageDrawnProvider = Provider<Future<void> Function()>((ref) => () async {});

/// Ends once the page of the open business has sent its own reads: they start while it is drawn, so one frame after the
/// business is known. It waits for no answer, so a slow read of the page holds nothing back. Kept while the list is held: only
/// an opening and a change of business wait, a list made again does not.
final _afterThePageProvider = FutureProvider.autoDispose<void>((ref) async {
  final drawn = ref.watch(pageDrawnProvider);
  try {
    await ref.watch(currentWorkspaceProvider.selectAsync((w) => w?.id));
  } on Object catch (e, st) {
    // the sources say themselves that they could not be read
    TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'attention: no business to wait for', error: e, stackTrace: st);
  }
  await drawn();
}, retry: (_, _) => null, name: '_afterThePageProvider');

/// Everything waiting on this person, in the order they should meet it. The page's own reads go out before it asks.
///
/// Read by the attention screen and the Overview. Every source the person
/// may see is asked at once; a source that fails gives one row naming it
/// instead of its lines, so the list is never blanked by one part and an
/// empty answer means every part answered "nothing".
@riverpod
Future<List<Attention>> attention(Ref ref) async {
  final sources = ref.watch(attentionSourcesProvider);
  // Who sees what, read before the first await.
  final features = ref.watch(enabledFeaturesSyncProvider);
  final held = ref.watch(myPermissionsProvider);
  await ref.watch(_afterThePageProvider.future);
  if (!ref.mounted) return const [];
  final answers = await Future.wait([
    for (final source in sources)
      readAttentionSource(ref, source, features, held),
  ]);
  final lines = rankAttention(withoutDoubles([for (final a in answers) ...a]));
  // The menu's count takes every answer of the list while a page keeps the
  // list live, so it never reads the sources a second time for itself. Only
  // a count that exists is told: the list never creates it.
  if (ref.mounted && ref.exists(attentionMenuCountProvider)) {
    ref.read(attentionMenuCountProvider.notifier).follow(lines);
  }
  return lines;
}

/// What a page shows of [attentionProvider]: its answer, except while another
/// business has just been opened or another account has signed in.
///
/// The list keeps its last lines while it is read again, which is right for
/// the same business and wrong for another one: the names and the amounts of
/// the business before would stand under the new one's name, and what one person
/// may see before the next. So from a change of business or of account until the
/// list answers, the pages have no line to show.
@riverpod
class ShownAttention extends _$ShownAttention {
  /// The business the shown lines are of.
  String? _business;

  /// Whether the own answer of the new business or account is still awaited.
  bool _waits = false;

  @override
  AsyncValue<List<Attention>> build() {
    onAccountChange(ref, () {
      _waits = true;
      ref.invalidateSelf();
    });
    final business = ref.watch(
      currentWorkspaceProvider.select((w) => w.value?.id),
    );
    final answer = ref.watch(attentionProvider);
    if (business != _business) {
      // The first business read is no change: nothing was shown before it.
      _waits = _business != null;
      _business = business;
    }
    if (_waits && answer.isLoading) return const AsyncLoading();
    _waits = false;
    return answer;
  }
}

/// The answers of some sources, read together for the menu's count: each
/// reading asks with a list of its own, so none is handed an earlier answer.
final _answersOf = FutureProvider.autoDispose
    .family<List<List<Attention>>, List<AttentionSource>>((ref, sources) {
      final features = ref.watch(enabledFeaturesSyncProvider);
      final held = ref.watch(myPermissionsProvider);
      return Future.wait([
        for (final source in sources)
          readAttentionSource(ref, source, features, held),
      ]);
    }, name: '_answersOf');

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go,
///   keeping what each source answered;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - after a change, reads only the sources the change touched, once
///   [menuCountQuiet] has passed without another and never twice within
///   [menuCountRest]; every [menuCountUnheard] such a reading takes along the
///   sources that no change reports on;
/// - starts over, at once, when the business, the account, the features or
///   the permissions that decide which sources open change.
/// Between those, it keeps its last value.
@Riverpod(keepAlive: true)
class AttentionMenuCount extends _$AttentionMenuCount {
  /// The business the current value counts, so a switch starts from none
  /// rather than show the previous business's number.
  String? _countedFor;

  /// The lines of work each source last answered, by its id; null until the
  /// list was read once for this business, these features and permissions.
  Map<String, List<Attention>>? _kept;

  /// The lines the number counts, for the entries that count their own part.
  List<Attention> _lines = const [];

  /// Whether the last lines lead elsewhere than the ones before, so the
  /// entries that count a part hear of it when the whole number stays.
  bool _moved = false;

  /// The sources to read again: touched by a change, or not readable the
  /// last time.
  final _touched = <String>{};

  /// When the oldest change still unread arrived.
  DateTime? _changedAt;

  /// When the count last began to read.
  DateTime? _readAt;

  /// When the sources no table reports on were last read.
  DateTime? _unheardAt;

  /// The reading to come. None runs while nothing has changed.
  Timer? _timer;

  /// The reads that have not answered yet.
  final _open = <ProviderSubscription<Object?>>{};

  @override
  int build() {
    // Selected by content: a save gives the business new sets of equal
    // features and permissions, and must not count again for that.
    final surfaceOn = ref.watch(
      enabledFeaturesSyncProvider.select(
        (f) => f.contains(WorkspaceFeature.decisionSurface),
      ),
    );
    ref
      ..watch(enabledFeaturesSyncProvider.select(Object.hashAllUnordered))
      ..watch(myPermissionsProvider.select(Object.hashAllUnordered));
    final business = ref.watch(
      currentWorkspaceProvider.select((w) => w.value?.id),
    );
    ref.onDispose(_startOver);
    onAccountChange(ref, () {
      _countedFor = null;
      ref.invalidateSelf();
    });
    final shown = business == _countedFor ? stateOrNull ?? 0 : 0;
    if (business != _countedFor || !surfaceOn) _lines = const [];
    _countedFor = business;
    // Nobody sees a count while the surface is off or outside a business,
    // so it costs no read.
    if (!surfaceOn || business == null) return 0;
    for (final table in attentionTables) {
      ref.listen(attentionChangeProvider(table), (_, _) => _changed(table));
    }
    _readList();
    return shown;
  }

  /// Takes the count of [lines], an answer of the list, and with it what
  /// each source answered. A part the list could not read keeps the lines it
  /// had, and is read again with the next change.
  void follow(List<Attention> lines) {
    final unread = {for (final part in unreadPartsOf(lines)) part.subject};
    final work = workLinesOf(lines);
    final kept = {for (final id in unread) id: _kept?[id] ?? <Attention>[]};
    for (final line in work) {
      (kept[line.source] ??= []).add(line);
    }
    _kept = kept;
    // The list read every source, so no earlier change is left to read.
    _touched
      ..clear()
      ..addAll(unread);
    _timer?.cancel();
    _changedAt = null;
    _unheardAt = ref.read(realClockProvider).now();
    _show(work);
  }

  /// Makes [lines] the ones counted.
  void _show(List<Attention> lines) {
    _moved = !listEquals(
      [for (final l in _lines) l.route],
      [for (final l in lines) l.route],
    );
    _lines = lines;
    state = lines.length;
    _moved = false;
  }

  @override
  bool updateShouldNotify(int previous, int next) =>
      _moved || super.updateShouldNotify(previous, next);

  /// How many of the counted lines open a page under one of [paths].
  int countAt(Set<String> paths) => _lines
      .where((l) => paths.any((p) => l.route?.startsWith(p) ?? false))
      .length;

  /// Marks the sources a change of [table] touched and, when the change is
  /// one the count reads after, sets the reading: [menuCountQuiet] after the
  /// last change, but never sooner than [menuCountRest] after the reading
  /// before nor later than that after the first change.
  void _changed(String table) {
    _touched.addAll(sourcesTouchedBy(ref, table));
    if (!readsAfter(table) || _touched.isEmpty) return;
    final now = ref.read(realClockProvider).now();
    final latest = (_changedAt ??= now).add(menuCountRest);
    var due = now.add(menuCountQuiet);
    if (due.isAfter(latest)) due = latest;
    final rested = _readAt?.add(menuCountRest);
    if (rested != null && due.isBefore(rested)) due = rested;
    var wait = due.difference(now);
    // The device's clock may have been set back or forward meanwhile.
    if (wait > menuCountRest) wait = menuCountRest;
    if (wait.isNegative) wait = Duration.zero;
    _timer?.cancel();
    _timer = Timer(wait, _readTouched);
  }

  /// Reads the touched sources again, with those nothing reports on once their
  /// answer is [menuCountUnheard] old, and counts the new answers with the
  /// kept ones of the others. While a page keeps the list, its answer serves.
  void _readTouched() {
    if (_kept == null || ref.container.exists(attentionProvider)) {
      _readList();
      return;
    }
    final now = ref.read(realClockProvider).now();
    final unheardAt = _unheardAt;
    if (unheardAt == null ||
        now.difference(unheardAt).abs() >= menuCountUnheard) {
      _touched.addAll(ref.read(unheardSourcesProvider));
      _unheardAt = now;
    }
    final sources = [
      for (final s in ref.read(attentionSourcesProvider))
        if (_touched.contains(s.id)) s,
    ];
    _begin();
    _readOnce(_answersOf(sources), (answers) {
      // Taken now: a page's answer may have replaced it while this one read.
      final kept = _kept ??= {};
      for (final (i, source) in sources.indexed) {
        if (unreadPartsOf(answers[i]).isEmpty) {
          kept[source.id] = answers[i];
        } else {
          _touched.add(source.id);
        }
      }
      _show(withoutDoubles([for (final lines in kept.values) ...lines]));
    });
  }

  /// Reads the whole list, for a count that has nothing kept yet or shares
  /// the reading of a page.
  void _readList() {
    _begin();
    _readOnce(attentionProvider, follow);
  }

  /// Notes that a reading begins now: what changed before it is in it.
  void _begin() {
    _touched.clear();
    _changedAt = null;
    _readAt = ref.read(realClockProvider).now();
  }

  /// Listens to [read] until it has an answer, hands it to [take] and lets it
  /// go: when no page keeps the list, it is disposed, and with it every
  /// source's watch. A failed read changes nothing rather than show none.
  void _readOnce<T>(
    ProviderListenable<AsyncValue<T>> read,
    void Function(T answer) take,
  ) {
    bool settled(AsyncValue<T> v) => !v.isLoading || v.hasError;
    // On the container, not this provider's ref: the subscription is
    // closed by hand as soon as the read answers, and a watch of the list
    // from this kept-alive count would keep the list alive with it.
    late final ProviderSubscription<AsyncValue<T>> sub;
    void close() {
      sub.close();
      _open.remove(sub);
    }

    sub = ref.container.listen(read, (_, next) {
      if (!settled(next)) return;
      close();
      if (next case AsyncData(:final value)) take(value);
    });
    _open.add(sub);
    final now = sub.read();
    if (settled(now)) {
      close();
      // The list answered already (a page keeps it): its value is the
      // count, set after this build returns.
      if (now case AsyncData(:final value)) {
        unawaited(Future.microtask(() {
          if (ref.mounted) take(value);
        }));
      }
    }
  }

  /// Drops the kept answers, the reading to come and the reads under way:
  /// they are of the business, the features or the permissions of before.
  void _startOver() {
    _timer?.cancel();
    for (final sub in _open) {
      sub.close();
    }
    _open.clear();
    _touched.clear();
    _changedAt = null;
    _unheardAt = null;
    _kept = null;
  }
}

/// Reads again the part a [line] of [AttentionAction.retryRead] names: the
/// figure of its source and the providers it reads, then the list. What the retry
/// row's tap does; the other sources keep what they answered.
void retryAttention(WidgetRef ref, Attention line) {
  final workspaceId = ref.read(currentWorkspaceProvider).value?.id;
  if (workspaceId != null) {
    ref.invalidate(waitingFigureProvider((workspaceId: workspaceId, source: line.subject)));
  }
  for (final source in ref.read(attentionSourcesProvider)) {
    if (source.id != line.subject) continue;
    for (final read in source.reads) {
      ref.invalidate(read);
    }
  }
  ref.invalidate(attentionProvider);
}

/// The number on the menu entry Invoices: the lines of What needs you whose
/// work is done on the invoicing pages. A part of [attentionMenuCountProvider],
/// so it reads nothing of its own.
final invoicesMenuCountProvider = Provider.autoDispose<int>((ref) {
  ref.watch(attentionMenuCountProvider);
  return ref
      .read(attentionMenuCountProvider.notifier)
      .countAt(const {'/invoices', '/invoicing/'});
});
