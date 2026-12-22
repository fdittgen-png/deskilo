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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/attention.dart';
import '../domain/workspace_feature.dart';
import 'attention_sources.dart';
import 'workspace_providers.dart';

part 'attention_providers.g.dart';

/// Everything waiting on this person, in the order they should meet it.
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
/// business has just been opened.
///
/// The list keeps its last lines while it is read again, which is right for
/// the same business and wrong for another one: the names and the amounts of
/// the business before would stand under the new one's name. So from a change
/// of business until the list answers, the pages have no line to show.
@riverpod
class ShownAttention extends _$ShownAttention {
  /// The business the shown lines are of.
  String? _business;

  /// Whether the new business's own answer is still awaited.
  bool _waits = false;

  @override
  AsyncValue<List<Attention>> build() {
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

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - reads once more when it is invalidated: by the realtime changes that
///   invalidate the list, or when the features or permissions that decide
///   which sources open change.
/// Between those, it keeps its last value.
@Riverpod(keepAlive: true)
class AttentionMenuCount extends _$AttentionMenuCount {
  /// The business the current value counts, so a switch starts from none
  /// rather than show the previous business's number.
  String? _countedFor;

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
    final kept = business == _countedFor ? stateOrNull ?? 0 : 0;
    _countedFor = business;
    // Nobody sees a count while the surface is off or outside a business,
    // so it costs no read.
    if (!surfaceOn || business == null) return 0;
    _readOnce();
    return kept;
  }

  /// Takes the count of [lines], an answer of the list.
  void follow(List<Attention> lines) => state = workLinesOf(lines).length;

  /// Listens to the list until it has an answer, then lets it go: when no
  /// page keeps the list, it is disposed, and with it every source's watch.
  /// A failed list keeps the last count rather than show none.
  void _readOnce() {
    bool settled(AsyncValue<List<Attention>> v) =>
        !v.isLoading || v.hasError;
    // On the container, not this provider's ref: the subscription is
    // closed by hand as soon as the list answers, and a watch of the list
    // from this kept-alive count would keep the list alive with it.
    late final ProviderSubscription<AsyncValue<List<Attention>>> sub;
    sub = ref.container.listen(attentionProvider, (_, next) {
      if (!settled(next)) return;
      sub.close();
      if (next case AsyncData(:final value)) follow(value);
    });
    ref.onDispose(sub.close);
    final now = sub.read();
    if (settled(now)) {
      sub.close();
      // The list answered already (a page keeps it): its value is the
      // count, set after this build returns.
      if (now case AsyncData(:final value)) {
        unawaited(Future.microtask(() {
          if (ref.mounted) follow(value);
        }));
      }
    }
  }
}

/// Reads again the part a [line] of [AttentionAction.retryRead] names: the
/// providers its source reads, then the list. What the retry row's tap does.
void retryAttention(WidgetRef ref, Attention line) {
  for (final source in ref.read(attentionSourcesProvider)) {
    if (source.id != line.subject) continue;
    for (final read in source.reads) {
      ref.invalidate(read);
    }
  }
  ref.invalidate(attentionProvider);
}
