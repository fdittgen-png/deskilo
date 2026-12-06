// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seams the app wires in main.dart that the Demo wires the same way: each derives from the Demo business's own
// switches, rights, settings and plan, so the Demo's screens behave as the app's. The Demo runs in its own root
// container (DemoWorkspace): a seam missing here leaves its provider at its default, and the Demo shows less than the
// app (Settings › Devices once listed no board). test/lint/demo_seams_test.dart keeps this list whole.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/till_wiring.dart'
    show
        cashReasonsEditableFromApp,
        counterDocumentChannelFromApp,
        counterSettingsEditorFromApp,
        drawerSettingsFromApp,
        mayLayOutTillsFromApp,
        tillBoardPlacesFromApp,
        tillBusinessFromApp,
        tillLayoutsOnFromApp,
        tillPassKeysFromApp,
        tillPassesOfferedFromApp,
        tillPrinterOnFromApp,
        tillSellingPlaceFromApp,
        tillSessionsFromApp;
import '../../features/reservations/providers/reservation_providers.dart'
    show audienceMembersFromReservations;
import '../../features/workspace/providers/settings_providers.dart'
    show activeSettingsFromWorkspace;
import '../../features/workspace/providers/workspace_roles_providers.dart'
    show audienceRolesFromWorkspace;

/// The till's policies (its sessions, cash reasons, selling place, passes, board places, drawer settings, receipt
/// channel, printer, layouts and the business it prints for), the members and roles a feature may name as an audience,
/// and the settings the booking windows and the quote validity read.
final List<Override> demoAppSeams = [
  tillSessionsFromApp,
  cashReasonsEditableFromApp,
  tillSellingPlaceFromApp,
  tillPassKeysFromApp,
  tillPassesOfferedFromApp,
  tillBoardPlacesFromApp,
  drawerSettingsFromApp,
  counterDocumentChannelFromApp,
  counterSettingsEditorFromApp,
  tillBusinessFromApp,
  tillPrinterOnFromApp,
  tillLayoutsOnFromApp,
  mayLayOutTillsFromApp,
  audienceMembersFromReservations,
  audienceRolesFromWorkspace,
  activeSettingsFromWorkspace,
];
