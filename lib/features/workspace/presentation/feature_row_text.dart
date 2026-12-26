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
  requires: switch (entry.requires) {
    final parent? => l10n.featureRequires(featureName(l10n, parent)),
    null => null,
  },
);
