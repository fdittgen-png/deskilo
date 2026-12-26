// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/feature_choice.dart';
import 'business_kind_names.dart';

/// The line that says who chose a switch and when, or null when a name it needs is not known here (a kind of business of a
/// newer server).
String? featureChoiceLine(AppLocalizations l10n, AppFormat format, FeatureChoice choice) {
  final date = format.date(choice.at);
  final state = choice.on ? 'on' : 'off';
  switch (choice.source) {
    case FeatureChoiceSource.byHand:
      final line = switch (choice.place) {
        FeatureChoicePlace.publicPage => l10n.featureChoicePublicPage(state, date),
        FeatureChoicePlace.assistantAccess => l10n.featureChoiceAssistantAccess(state, date),
        null => l10n.featureChoiceByHand(state, date),
      };
      final by = choice.by;
      return by == null ? line : l10n.featureChoiceNamed(line, by);
    case FeatureChoiceSource.businessKind:
      final kind = businessKindLabel(l10n, choice.kind ?? '');
      return kind == null ? null : l10n.featureChoiceKind(state, kind, date);
    case FeatureChoiceSource.setup:
      return l10n.featureChoiceSetup(state, date);
    case FeatureChoiceSource.setupAssistant:
      return l10n.featureChoiceSetupAssistant(state, date);
    case FeatureChoiceSource.savedConfiguration:
      final (name, version) = (choice.name, choice.version);
      if (name == null || version == null) return null;
      return l10n.featureChoiceConfiguration(state, name, version, date);
    case FeatureChoiceSource.file:
      return l10n.featureChoiceFile(state, date);
    case FeatureChoiceSource.creation:
      return l10n.featureChoiceCreation(state, date);
    case FeatureChoiceSource.deployment:
      return l10n.featureChoiceDeployment(state, date);
  }
}
