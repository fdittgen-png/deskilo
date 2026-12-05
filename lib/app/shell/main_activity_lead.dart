// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- what the business puts first among the main activities, read from its settings
// (menu.staff_first_activity, menu.member_first_activity). While the settings load, or on a server that predates
// them, the registry's defaults stand: each role's own order.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/active_settings.dart';
import '../../core/settings/setting_defaults.g.dart';
import 'main_activities.dart';

/// The active business's lead.
final mainActivityLeadProvider = Provider<MainActivityLead>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  String code(String key, String fallback) =>
      settings != null && settings.definitions.containsKey(key)
      ? settings.read<String>(key)
      : fallback;
  return MainActivityLead.fromCodes(
    staff: code(
      'menu.staff_first_activity',
      SettingDefaults.menuStaffFirstActivity,
    ),
    member: code(
      'menu.member_first_activity',
      SettingDefaults.menuMemberFirstActivity,
    ),
  );
});
