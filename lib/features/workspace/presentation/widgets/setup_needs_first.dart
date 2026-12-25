// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an addition of the setup needs before it can come, in words: said under the question that asks for it and in the
// advanced choices.
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';

/// "It needs first: ..." with the names of the features that are [missing].
String setupNeedsFirst(AppLocalizations l10n, List<WorkspaceFeature> missing) =>
    l10n.setupAdditionConflict(missing.map((f) => featureName(l10n, f)).join(', '));
