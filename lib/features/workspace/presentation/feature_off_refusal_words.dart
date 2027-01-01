// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/trace/feature_off_detail.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_feature_keys.dart';
import 'feature_names.dart';
import 'screens/features_screen.dart';

/// What the running app knows of a function that is off: the one [toSwitchOn] (a function on beneath one that is off
/// needs that other one), whether the person [may] change functions, and whether to say [askOwner] because they may not.
typedef FeatureOffFacts = ({WorkspaceFeature toSwitchOn, bool may, bool askOwner});

/// Reads the [FeatureOffFacts] of a function that is off.
typedef FeatureOffReader = FeatureOffFacts Function(WorkspaceFeature off);

/// The sentence and the way out when the server refused because a function is switched off. The table of refusals has no
/// business and no person, so the running app lends it its [reader].
abstract final class FeatureOffRefusal {
  static FeatureOffReader? _reader;

  /// Registers the sentence and the way out, before the tables that word the same code without a function in it.
  static void register() => FeatureRefusals.register(_words, link: _link);

  /// The app that is shown answers with [reader].
  static void readWith(FeatureOffReader reader) => _reader = reader;

  /// The app that lent [reader] is gone; another that came meanwhile keeps its own.
  static void stopReadingWith(FeatureOffReader reader) {
    if (_reader == reader) _reader = null;
  }

  /// The function a refusal names, or null when it names none this version knows.
  static WorkspaceFeature? _offIn(String code, String? details) =>
      switch (featureOffKeyOf(code, details)) { final key? => workspaceFeatureOfKey(key), null => null };

  /// That the function is off and, for whoever may not change it, whom to ask.
  static String? _words(AppLocalizations l10n, String code, String? details) {
    final off = _offIn(code, details);
    if (off == null) return null;
    final facts = _reader?.call(off);
    final name = featureName(l10n, facts?.toSwitchOn ?? off);
    return facts?.askOwner ?? false ? l10n.refusalFunctionOffAskOwner(name) : l10n.refusalFunctionOff(name);
  }

  /// The button that opens the function in Features, for whoever may change it.
  static RefusalAction? _link(AppLocalizations l10n, String code, String? details) {
    final off = _offIn(code, details);
    final facts = off == null ? null : _reader?.call(off);
    return facts == null || !facts.may
        ? null
        : RefusalAction.open(l10n.closedPageSwitchOn, FeaturesScreen.locationOf(facts.toSwitchOn), ofPage: true);
  }
}
