// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1564 — every per-device preference, kept in memory for as long as a scope of its own lives: the Demo's, and a visit's to the made-up
// businesses (look_workspace.dart).
//
// A separate root container does not replace SharedPreferences: each of these resolved to its `Prefs…Store` and wrote to the real app's
// memory. `DefaultWorkspaceId` was the sharpest — it reads "signed in" from the overridden auth repository, asks the fixture for a server
// default, gets null and writes it through, and a null write is `prefs.remove`. Entering Demo deleted the member's real default profile.
import 'package:deskilo/features/directory/providers/directory_location_providers.dart';
import 'package:deskilo/features/directory/providers/discovery_view_providers.dart';
import 'package:deskilo/features/directory/providers/saved_places_providers.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import '../../app/shell/desk_navigation.dart';
import '../../app/shell/main_activity_device.dart';
import '../../app/shell/shell_bar_visibility.dart';
import '../../features/plan/providers/default_level_controller.dart';
import '../../features/reservations/providers/default_period_controller.dart';
import '../../features/workspace/application/creation_intent.dart';
import '../backend/backend_settings.dart';
import '../cache/cache_store.dart';
import '../devices/board_ready_waits.dart';
import '../devices/pairing_waits.dart';
import '../devices/usb_recovery_waits.dart';
import '../files/save_folder_store.dart';
import '../locale/locale_controller.dart';
import '../navigation/navigation_style.dart';
import '../push/push_address_store.dart';
import '../push/push_opt_out.dart';
import '../scan/front_camera.dart';
import '../scan/scan_prefs.dart';
import '../storage/active_workspace_store.dart';
import '../storage/booking_intent_store.dart';
import '../storage/entry_intent_store.dart';
import '../storage/help_hint_store.dart';
import '../storage/note_seen_store.dart';
import '../storage/notification_filter_store.dart';
import '../storage/pane_width_store.dart';
import '../storage/space_prefs_store.dart';
import '../theme/theme_controller.dart';
import '../webmcp/webmcp_device_switch.dart';
import 'data/device_prefs.dart' show DemoDevicePrefs;

/// The overrides that keep what the app would write on this device in [prefs].
List<Override> deviceInMemory(DemoDevicePrefs prefs) => [
  localeStoreProvider.overrideWithValue(prefs.locale),
  themeStoreProvider.overrideWithValue(prefs.theme),
  navigationStyleStoreProvider.overrideWithValue(prefs.navigationStyle),
  ..._shell(prefs),
  pushOptOutStoreProvider.overrideWithValue(prefs.pushOptOut),
  webMcpSwitchStoreProvider.overrideWithValue(prefs.webMcpSwitch),
  frontCameraStoreProvider.overrideWithValue(prefs.frontCamera),
  activeWorkspaceStoreProvider.overrideWithValue(prefs.activeWorkspace),
  defaultWorkspaceStoreProvider.overrideWithValue(prefs.defaultWorkspace),
  defaultLevelStoreProvider.overrideWithValue(prefs.defaultLevel),
  defaultPeriodStoreProvider.overrideWithValue(prefs.defaultPeriod),
  notificationFilterStoreProvider.overrideWithValue(prefs.notificationFilters),
  helpHintStoreProvider.overrideWithValue(prefs.helpHints),
  spacePrefsStoreProvider.overrideWithValue(prefs.spacePrefs),
  noteSeenStoreProvider.overrideWithValue(prefs.noteSeen),
  backendSettingsStoreProvider.overrideWithValue(prefs.backend),
  // #1650 — the resumable errand is device state too.
  entryIntentStoreProvider.overrideWithValue(prefs.entryIntent),
  creationDraftStoreProvider.overrideWithValue(prefs.creationDraft),
  bookingIntentStoreProvider.overrideWithValue(prefs.bookingIntents),
  // The file cache is device state too: the real one writes the
  // demonstration's synthetic rows to the device filesystem.
  cacheStoreProvider.overrideWithValue(prefs.cache),
  savedPlacesStoreProvider.overrideWithValue(prefs.savedPlaces),
  discoveryViewStoreProvider.overrideWithValue(prefs.discoveryView),
  directoryLocationMemoryProvider.overrideWithValue(prefs.directoryLocations),
  // #3613 — the folder a desktop save dialog starts in.
  saveFolderStoreProvider.overrideWithValue(prefs.saveFolder),
];

/// How the shell and the desk are drawn on this device (the bar swiped
/// away, the swipe hint seen, the rail, #3607's record pane widths).
List<Override> _shell(DemoDevicePrefs prefs) => [
  shellBarHiddenStoreProvider.overrideWithValue(prefs.shellBarHidden),
  shellSwipeCoachStoreProvider.overrideWithValue(prefs.shellSwipeCoach),
  deskRailCollapsedStoreProvider.overrideWithValue(prefs.deskRailCollapsed),
  paneWidthStoreProvider.overrideWithValue(prefs.paneWidths),
  mainActivityFirstStoreProvider.overrideWithValue(prefs.mainActivityFirst),
  scanPrefsStoreProvider.overrideWithValue(prefs.scanPrefs),
  pushAddressStoreProvider.overrideWithValue(prefs.pushAddress),
  pairingWaitsStoreProvider.overrideWithValue(prefs.pairingWaits),
  recoveryWaitsStoreProvider.overrideWithValue(prefs.recoveryWaits),
  readyWaitsStoreProvider.overrideWithValue(prefs.readyWaits),
];
