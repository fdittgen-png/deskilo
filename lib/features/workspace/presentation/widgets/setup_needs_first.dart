// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an addition of the setup needs before it can come, in words: said under the question that asks for it and in the
// advanced choices.
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/setup_needed_level.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';

/// How many features the line names before it counts the rest.
const _named = 3;

/// "It needs first: ..." in one short line: the level that brings all of [missing], by the names the page gives the
/// process and the level; without such a level the first features of [missing] and how many more there are.
String setupNeedsFirst(AppLocalizations l10n, List<WorkspaceFeature> missing) {
  if (levelThatBrings(missing) case (:final process, :final level)) {
    return l10n.setupNeedsLevel(l10n.setupProcessName(process.name), l10n.setupLevelName('${process.name}_$level'));
  }
  final features = missing.take(_named).map((f) => featureName(l10n, f)).join(', ');
  final more = missing.length - _named;
  return more > 0 ? l10n.setupNeedsFeaturesAndMore(features, more) : l10n.setupAdditionConflict(features);
}
