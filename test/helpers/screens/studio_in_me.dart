// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the reference studio of the Demo in Me: its timetable, Bruno's own bookings, its name and time
// zone as the Demo wires them (demoMySessionsOverride), behind the real Me shell, opened on Discover. Shared by the Demo
// studio journey and the class tap budgets.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../features/me/me_app.dart';
import '../mock_providers.dart';

/// The Demo studio opened on Me's Discover: its fixture, and the calendar files handed out by name.
typedef StudioInMe = ({DemoFixture fixture, Map<String, String> saved});

/// Pumps Me at [size] over the Demo's reference studio, on Discover or at [at]; [more] adds overrides after the studio's.
Future<StudioInMe> pumpStudioInMe(
  WidgetTester tester, {
  required Size size,
  List<Override> more = const [],
  String at = '/me/discover',
}) async {
  final fixture = DemoFixture.build();
  final saved = <String, String>{};
  final rows = {for (final w in fixture.workspaces.workspaces) w.id: w};
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    size: size,
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      ...demoMySessionsOverride(
        fixture.money,
        (_) => DemoPersona.member.memberId,
        demoFirstSpaceId,
        nameOf: (id) => rows[id]?.name ?? id,
        zoneOf: (id) => rows[id]?.timezone,
      ),
      typedFileSaverProvider.overrideWithValue(({required Uint8List bytes, required String fileName}) async {
        saved[fileName] = utf8.decode(bytes);
        return SavedFile('/downloads/$fileName');
      }),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      ...more,
    ],
  );
  await goTo(tester, router, at);
  return (fixture: fixture, saved: saved);
}

/// Brings [finder] into view in the class directory's list (the last vertical scroll on screen); [up] scrolls back.
Future<void> showInClasses(WidgetTester tester, Finder finder, {bool up = false}) async {
  final list = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).last;
  await tester.scrollUntilVisible(finder, up ? -200 : 200, scrollable: list);
  await tester.pumpAndSettle();
}
