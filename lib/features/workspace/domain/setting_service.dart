// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A setting that names a service of the business's catalogue holds its id, picked in the app by its name. An id that names
// no service on offer any more is said to be so, never shown as an id.

/// The setting that names the service the hire of a room is invoiced as.
const settingKeyRoomHireService = 'sessions.room_hire_service';

/// A service a setting may name: one of the business's own, on offer.
typedef SettingService = ({String id, String name});

/// The service the setting's [value] names among [services]; null when it names none of them.
SettingService? serviceOfSetting(String value, List<SettingService> services) {
  final id = value.trim().toLowerCase();
  return services.where((s) => s.id.toLowerCase() == id).firstOrNull;
}
