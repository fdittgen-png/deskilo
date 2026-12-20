// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the wall tablet shows follows what the business runs: a business with places keeps its plan (and gets the door
// beside it once sessions are on), a studio without places gets the door alone.
import 'package:deskilo/app/routes/kiosk_route.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the terminal follows places and sessions', () {
    const places = WorkspaceFeature.placeBooking,
        sessions = WorkspaceFeature.sessions;
    expect(
      kioskTerminalOf({WorkspaceFeature.kioskMode, places}),
      KioskTerminal.places,
    );
    expect(
      kioskTerminalOf({WorkspaceFeature.kioskMode, places, sessions}),
      KioskTerminal.placesAndDoor,
    );
    expect(
      kioskTerminalOf({WorkspaceFeature.kioskMode, sessions}),
      KioskTerminal.door,
    );
    expect(
      kioskTerminalOf({WorkspaceFeature.kioskMode}),
      KioskTerminal.nothing,
    );
  });

  test('the terminal needs neither places nor sessions to be switched on: it is a root of the hierarchy', () {
    expect(featureManifest[WorkspaceFeature.kioskMode]?.requires, isNull);
    // a studio with places off keeps the terminal and its children effective
    final effective = effectiveFeatures({
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.kioskEnrolment,
      WorkspaceFeature.services,
      WorkspaceFeature.sessions,
    });
    expect(
      effective,
      containsAll({
        WorkspaceFeature.kioskMode,
        WorkspaceFeature.kioskEnrolment,
      }),
    );
  });
}
