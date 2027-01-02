// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1564 — the device preferences a Demo session owns.
//
// ADR 0028 put Demo at the repository seam, and the repositories were
// the only thing it overrode. A preference is not a repository, so every
// per-device store kept resolving to its `SharedPreferences` impl inside
// the Demo scope — and the demonstration was writing to the real app's
// memory.
//
// It was worse than sharing. `DefaultWorkspaceId.build` reads the
// signed-in state from the OVERRIDDEN auth repository, so in Demo it
// answers "signed in", asks the fixture for the server default, gets
// null, and writes that null through `DefaultWorkspaceStore` — where a
// null write is `prefs.remove`. Merely tapping "Explore the demo
// workspace" deleted the member's real default profile. Editing Settings
// → Server inside Demo repointed the real app at the next start.
//
// So a session owns a copy of each store. It is a COPY rather than a
// reader of the device's values on purpose: a demonstration starts from
// the canonical dataset, not from whatever this phone happens to
// remember, and nothing it changes may travel the other way. The stores
// live on the fixture, which settles the lifetime for free — they
// survive a persona switch (same fixture), come back canonical on Reset
// (new fixture) and are dropped on Leave (the fixture is dropped).
import 'package:deskilo/app/shell/main_activity_device.dart';
import 'package:deskilo/app/shell/shell_bar_visibility.dart';
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/scan/scan_prefs.dart';
import 'package:deskilo/core/storage/booking_intent_store.dart';
import 'package:deskilo/core/storage/entry_intent_store.dart';
import 'package:deskilo/core/storage/help_hint_store.dart';
import 'package:deskilo/core/storage/note_seen_store.dart';
import 'package:deskilo/core/storage/notification_filter_store.dart';
import 'package:deskilo/core/storage/pane_width_store.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/core/theme/theme_controller.dart';
import 'package:deskilo/features/directory/domain/directory_location_memory.dart';
import 'package:deskilo/features/directory/domain/discovery_view.dart';
import 'package:deskilo/features/directory/domain/saved_place.dart';
import 'package:deskilo/features/reservations/providers/default_period_controller.dart';

import '../../../features/workspace/application/creation_intent.dart';
import '../../files/save_folder_store.dart';
import '../../push/push_address_store.dart';
import '../../push/push_opt_out.dart';
import '../../webmcp/webmcp_device_switch.dart';
import 'default_level_store.dart';
import 'stores.dart';

/// In-memory [LocaleStore] (#147) — the language override a session
/// picks lasts as long as the session.
class InMemoryLocaleStore implements LocaleStore {
  String? languageCode;

  @override
  Future<String?> read() async => languageCode;

  @override
  Future<void> write(String? code) async => languageCode = code;

  /// #3601 — the Demo opens in the language the app is shown in: [shown] is
  /// taken only while the session has no language of its own, so a choice made
  /// inside the Demo is kept.
  void adopt(String? shown) {
    if (shown != null && languageCode == null) languageCode = shown;
  }
}

/// #4359 -- the scanner's timing and terminator, kept in the demonstration's own memory.
class InMemoryScanPrefsStore implements ScanPrefsStore {
  ScanPrefs _prefs = const ScanPrefs();

  @override
  Future<ScanPrefs> read() async => _prefs;

  @override
  Future<void> write(ScanPrefs prefs) async => _prefs = prefs;
}

/// In-memory [ThemeStore] (#160).
class InMemoryThemeStore implements ThemeStore {
  String? mode;

  /// Takes over what the app around is [shown] in, while nothing was chosen here.
  void adopt(String? shown) => mode ??= shown;

  @override
  Future<String?> read() async => mode;

  @override
  Future<void> write(String? next) async => mode = next;
}

/// In-memory [NavigationStyleStore] (#969), so no widget test and no
/// Demo session touches SharedPreferences.
class InMemoryNavigationStyleStore implements NavigationStyleStore {
  InMemoryNavigationStyleStore({this.style});
  String? style;
  @override
  Future<String?> read() async => style;
  @override
  Future<void> write(String? style) async => this.style = style;
}

/// #3607 — the record pane's width per list, in memory.
class InMemoryPaneWidthStore implements PaneWidthStore {
  final Map<String, String> widths = {};

  @override
  Future<String?> read(String list) async => widths[list];

  @override
  Future<void> write(String list, String? width) async =>
      width == null ? widths.remove(list) : widths[list] = width;
}

/// #4620 — the main activity this device puts first, in memory.
class InMemoryMainActivityFirstStore implements MainActivityFirstStore {
  String? activity;
  @override
  Future<String?> read() async => activity;
  @override
  Future<void> write(String? activity) async => this.activity = activity;
}

/// #1173 — one of the two shell flags (bar swiped away, swipe hint seen).
class InMemoryShellFlagStore implements ShellFlagStore {
  InMemoryShellFlagStore({this.value = false});

  bool value;

  /// How many times the flag was written — the proof a choice persists.
  int writes = 0;

  @override
  Future<bool> read() async => value;

  @override
  Future<void> write({required bool value}) async {
    this.value = value;
    writes++;
  }
}

/// Every per-device preference one Demo session keeps to itself.
///
/// In-memory [PushAddressStore]; one store in two runs plays a restart of the app.
class InMemoryPushAddressStore implements PushAddressStore {
  PushAddress address = PushAddress.free;

  @override
  Future<PushAddress> read() async => address;

  @override
  Future<void> write(PushAddress address) async => this.address = address;
}

/// In-memory [PushOptOutStore] (#1914).
class InMemoryPushOptOutStore implements PushOptOutStore {
  bool optedOut = false;

  @override
  Future<bool> read() async => optedOut;

  @override
  Future<void> write({required bool optedOut}) async => this.optedOut = optedOut;
}

/// In-memory [WebMcpSwitchStore] (#2504).
class InMemoryWebMcpSwitchStore implements WebMcpSwitchStore {
  bool on = false;

  @override
  Future<bool> read() async => on;

  @override
  Future<void> write({required bool on}) async => this.on = on;
}

/// The set is not a judgement call: `demo_scope_test` reads the app's
/// own source for providers built on a `Prefs…Store` and fails until
/// each one is here and in `demoOverrides`, so a NEW preference cannot
/// quietly write to the device from inside a demonstration.
class DemoDevicePrefs {
  final InMemoryLocaleStore locale = InMemoryLocaleStore();
  final InMemoryThemeStore theme = InMemoryThemeStore();
  final InMemoryNavigationStyleStore navigationStyle =
      InMemoryNavigationStyleStore();

  /// The bar starts shown and the coach mark starts SEEN — a visitor who
  /// is being shown the product should not also be shown a gesture hint.
  final InMemoryShellFlagStore shellBarHidden = InMemoryShellFlagStore();
  final InMemoryShellFlagStore shellSwipeCoach = InMemoryShellFlagStore(value: true);

  /// #3603 — the desk's sidebar starts with its labels.
  final InMemoryShellFlagStore deskRailCollapsed = InMemoryShellFlagStore();
  final InMemoryPaneWidthStore paneWidths = InMemoryPaneWidthStore();
  final InMemoryMainActivityFirstStore mainActivityFirst = InMemoryMainActivityFirstStore();

  /// #4359 — the scanner's device settings.
  final InMemoryScanPrefsStore scanPrefs = InMemoryScanPrefsStore();

  /// #5124 — the waits while a board on this device's cable is connected.
  final InMemoryPairingWaitsStore pairingWaits = InMemoryPairingWaitsStore();

  /// #5125 — the limits of the search for a board this device hosts.
  final InMemoryRecoveryWaitsStore recoveryWaits = InMemoryRecoveryWaitsStore();

  /// #5127 — the waits for a board just written, and how long a backup left behind is kept.
  final InMemoryReadyWaitsStore readyWaits = InMemoryReadyWaitsStore();

  /// #1914 — push opt-out, kept in the demonstration's own memory.
  final InMemoryPushOptOutStore pushOptOut = InMemoryPushOptOutStore();

  /// Where the push address stands, which a demonstration never has.
  final InMemoryPushAddressStore pushAddress = InMemoryPushAddressStore();

  /// #2504 — the WebMCP device switch, off and kept in memory.
  final InMemoryWebMcpSwitchStore webMcpSwitch = InMemoryWebMcpSwitchStore();

  final InMemoryFrontCameraStore frontCamera = InMemoryFrontCameraStore();
  final InMemoryActiveWorkspaceStore activeWorkspace =
      InMemoryActiveWorkspaceStore();
  final InMemoryDefaultWorkspaceStore defaultWorkspace =
      InMemoryDefaultWorkspaceStore();
  final InMemoryDefaultLevelStore defaultLevel = InMemoryDefaultLevelStore();
  final InMemoryDefaultPeriodStore defaultPeriod = InMemoryDefaultPeriodStore();
  final InMemoryNotificationFilterStore notificationFilters =
      InMemoryNotificationFilterStore();
  final InMemoryHelpHintStore helpHints = InMemoryHelpHintStore();
  final InMemorySpacePrefsStore spacePrefs = InMemorySpacePrefsStore();
  final InMemoryNoteSeenStore noteSeen = InMemoryNoteSeenStore();

  /// The public pages a visitor bookmarks stay inside the demonstration.
  final InMemorySavedPlacesStore savedPlaces = InMemorySavedPlacesStore();

  /// So is the list-or-map choice and the map provider accepted.
  final InMemoryDiscoveryViewStore discoveryView = InMemoryDiscoveryViewStore();

  /// #3684 -- and the places the map found for the visitor.
  final InMemoryDirectoryLocationMemory directoryLocations =
      InMemoryDirectoryLocationMemory();

  /// #780 — which Supabase instance the device talks to. The one a
  /// visitor could change from Settings → Server, and the one the real
  /// app reads at start-up: the reason this file exists.
  final InMemoryBackendSettingsStore backend = InMemoryBackendSettingsStore();

  /// #1650 — what the person came to do. A visitor's errand inside the
  /// demonstration is the demonstration's; the live draft is neither
  /// read nor spent by entering it.
  final InMemoryEntryIntentStore entryIntent = InMemoryEntryIntentStore();

  /// #3613 — the folder a visitor's desktop save dialog last used.
  final InMemorySaveFolderStore saveFolder = InMemorySaveFolderStore();

  /// #1855 — a visitor's interrupted booking is the demonstration's; the
  /// device's real ledger is neither read nor written by entering it.
  final InMemoryBookingIntentStore bookingIntents =
      InMemoryBookingIntentStore();

  /// #1636 — a creation a visitor started stays inside the demonstration.
  final InMemoryCreationDraftStore creationDraft = InMemoryCreationDraftStore();

  /// The file cache is device state too — the real store writes to the
  /// device filesystem, and a demonstration's synthetic rows have no
  /// business in it.
  final InMemoryCacheStore cache = InMemoryCacheStore();
}
