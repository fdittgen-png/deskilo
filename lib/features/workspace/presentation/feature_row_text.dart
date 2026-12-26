// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words a function is found by among the switches of the Features screen:
// the same for its list and for its table at the desk.
import '../../../l10n/app_localizations.dart';
import '../domain/feature_switch_rows.dart';
import '../domain/workspace_feature.dart';
import 'feature_copy.dart';
import 'feature_names.dart';

/// The name, the description and the "Requires" line of [entry], in the reader's language.
FeatureRowText featureRowText(AppLocalizations l10n, FeatureManifestEntry entry) => (
  name: featureName(l10n, entry.feature),
  description: featureDescription(l10n, entry.feature),
  requires: switch (featureStandsOnNames(l10n, entry)) {
    '' => null,
    final names => l10n.featureRequires(names),
  },
);

/// What [entry] stands on directly, by name: its parent and then what else it needs; empty for a function on its own.
String featureStandsOnNames(AppLocalizations l10n, FeatureManifestEntry entry) =>
    [?entry.requires, ...entry.alsoNeeds].map((f) => featureName(l10n, f)).join(', ');
