// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the group a setting is shown under, as the registry names it
// (`group_key`), decoded once for its words. A group a newer server adds is
// [SettingGroup.unknown] and is shown by its key.

/// The topic a setting is listed under on the settings screens.
enum SettingGroup {
  dunning('dunning'),
  security('security'),
  booking('booking'),
  calendar('calendar'),
  billing('billing'),
  directory('directory'),
  presence('presence'),
  messaging('messaging'),
  readiness('readiness'),
  vat('vat'),
  kpi('kpi'),
  personal('personal'),
  records('records'),
  business('business'),
  region('region'),
  compatibility('compatibility'),
  diagnostics('diagnostics'),

  /// A group this app does not name.
  unknown('');

  const SettingGroup(this.wire);

  /// The key the registry stores.
  final String wire;

  /// [raw] as this app reads it; a group it does not know is [unknown].
  static SettingGroup fromWire(String? raw) {
    for (final g in values) {
      if (g != unknown && g.wire == raw) return g;
    }
    return unknown;
  }
}
