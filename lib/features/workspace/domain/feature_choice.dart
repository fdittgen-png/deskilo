// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// On which way a switch was set, as the server names it in the record of the switches.
enum FeatureChoiceSource {
  /// A person pressed the switch.
  byHand('by_hand'),

  /// The switches of a kind of business were taken over.
  businessKind('business_kind'),

  /// The setup in the app.
  setup('setup'),

  /// The setup through an assistant.
  setupAssistant('setup_assistant'),

  /// A saved configuration was applied.
  savedConfiguration('saved_configuration'),

  /// The file of a configuration was read in.
  file('file'),

  /// The business was created with it.
  creation('creation'),

  /// It came with the installation.
  deployment('deployment');

  const FeatureChoiceSource(this.wire);

  /// The word the server writes.
  final String wire;

  /// The source [wire] names; null for one this app does not know yet.
  static FeatureChoiceSource? fromWire(String wire) {
    for (final source in values) {
      if (source.wire == wire) return source;
    }
    return null;
  }
}

/// The page, other than Features, on which a switch was set by hand.
enum FeatureChoicePlace {
  /// The page of the public profile.
  publicPage('public_page'),

  /// The page that lets assistants in.
  assistantAccess('assistant_access');

  const FeatureChoicePlace(this.wire);

  /// The word the server writes.
  final String wire;

  /// The page [wire] names; null for Features itself and for a page this app does not know yet.
  static FeatureChoicePlace? fromWire(String? wire) {
    for (final place in values) {
      if (place.wire == wire) return place;
    }
    return null;
  }
}

/// Who chose a switch as it stands now, when, and on which way.
class FeatureChoice {
  /// The last change of a switch, which left it [on] or off [at] a moment.
  const FeatureChoice({
    required this.on,
    required this.at,
    required this.source,
    this.place,
    this.kind,
    this.name,
    this.version,
    this.by,
  });

  /// How the switch was left.
  final bool on;

  /// When it was set.
  final DateTime at;

  /// On which way.
  final FeatureChoiceSource source;

  /// The page it was set on by hand, when that is not Features.
  final FeatureChoicePlace? place;

  /// The code of the kind of business it came with.
  final String? kind;

  /// The name of the saved configuration it came with.
  final String? name;

  /// The version of that configuration.
  final String? version;

  /// The name of the person who set it by hand; only when the server names one to the reader.
  final String? by;
}

/// Reads who chose the switches of a business.
abstract interface class FeatureChoicesReader {
  /// The last choice of each function of [workspaceId]. A function without a record is left out, and so is one whose source
  /// this app does not know.
  Future<Map<WorkspaceFeature, FeatureChoice>> choices(String workspaceId);
}
