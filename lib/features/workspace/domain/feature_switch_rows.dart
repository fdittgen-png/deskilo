// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which switches the Features screen lists for what the owner typed and
// chose, and how many switches differ from what the business started with.
// The list and the table at the desk both ask here.
//
// Pure Dart.
library;

import '../../../core/text/collation.dart';
import 'workspace_feature.dart';

/// The words a switch row is found by: its name, its description and its
/// "Requires" line, already in the reader's language.
typedef FeatureRowText = ({String name, String description, String? requires});

/// What a business starts with when nobody has said which kind it is.
final Set<WorkspaceFeature> generalStartFeatures = resolveEnabledFeatures(defaultFeatureFlagsForNewWorkspace());

/// Whether the switch of [entry] was moved: its stored state in [raw] is not the one the business had on its first day
/// ([start]).
// Never the default of the registry: a platform function that is on by default there is off in a new business, and a
// kind switches on what its businesses need, so neither is something the owner moved.
bool featureChanged(
  FeatureManifestEntry entry, {
  required Set<WorkspaceFeature> raw,
  required Set<WorkspaceFeature> start,
}) => raw.contains(entry.feature) != start.contains(entry.feature);

/// The rows of [manifest] the list shows, and how many of ALL rows were
/// [changed]: the "Changed" count is what the space has moved, so no filter
/// narrows it. Those [query] finds by their name come first, then the others,
/// each group in manifest order.
///
/// A row is shown when it passes "Changed" ([changedOnly]), the maturity
/// filter ([maturityMatches]) and [query]. [textOf] is read only for rows the
/// first two filters keep.
({List<FeatureManifestEntry> rows, int changedCount}) featureSwitchRows(
  Iterable<FeatureManifestEntry> manifest, {
  required bool Function(FeatureManifestEntry entry) changed,
  required String query,
  required bool changedOnly,
  required bool Function(FeatureManifestEntry entry) maturityMatches,
  required FeatureRowText Function(FeatureManifestEntry entry) textOf,
}) {
  final byName = <FeatureManifestEntry>[], byWords = <FeatureManifestEntry>[];
  var changedCount = 0;
  for (final entry in manifest) {
    final moved = changed(entry);
    if (moved) changedCount++;
    if (changedOnly && !moved) continue;
    if (!maturityMatches(entry)) continue;
    final rank = featureRowRank(query, textOf(entry));
    if (rank == null) continue;
    (rank == 0 ? byName : byWords).add(entry);
  }
  return (rows: [...byName, ...byWords], changedCount: changedCount);
}

/// How [query] finds a row: 0 by its name, 1 by its description or its
/// "Requires" line too, because an owner who does not know a feature's name
/// searches for what it does ("reminder" finds *Payment reminders*); null when
/// it does not. Every word typed must be the start of a word of the row, so
/// that "VAT" does not find "activate". An empty query finds every row.
int? featureRowRank(String query, FeatureRowText text) {
  final typed = _words(query);
  final name = _words(text.name);
  if (_startsAll(typed, name)) return 0;
  final all = [...name, ..._words(text.description), ..._words(text.requires ?? '')];
  return _startsAll(typed, all) ? 1 : null;
}

/// What stands between two words: anything that is no letter and no digit.
final _between = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// The words of [text], folded as every search of the app folds them.
List<String> _words(String text) => [
  for (final word in foldForSearch(text).split(_between))
    if (word.isNotEmpty) word,
];

/// Whether each of [typed] begins one of [words].
bool _startsAll(List<String> typed, List<String> words) => typed.every((t) => words.any((w) => w.startsWith(t)));
