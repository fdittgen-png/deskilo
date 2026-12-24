// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names of steps and results that belong to no single feature. They are
// written into kept recordings and guides: a name is never changed.

/// Moving between pages.
abstract final class NavigationActions {
  /// Going back to where one came from.
  static const back = 'navigation.back';
}

/// How the save of a setting can end, in every feature that has settings.
abstract final class SettingOutcomes {
  static const saved = 'setting.saved';

  /// Held by a policy for a decision.
  static const pending = 'setting.pending';
  static const notSaved = 'setting.not_saved';

  /// Sent, but no answer anybody can vouch for (a reload that failed).
  static const unknown = 'setting.unknown';

  static const all = {saved, pending, notSaved, unknown};
}
