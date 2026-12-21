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
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/attention.dart';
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
  return rankAttention(withoutDoubles([for (final a in answers) ...a]));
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
