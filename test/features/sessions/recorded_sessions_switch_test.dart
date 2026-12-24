// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pages of the sessions that stand open while filming starts or ends: the names of before are gone at once, also when
// the second read is slow or fails, and nothing can be opened from them.
import 'dart:async';

import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/presentation/class_publishing.dart';
import 'package:deskilo/features/sessions/presentation/session_practitioners_screen.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/screens/business_calendar.dart';

/// The practitioner of the business, a member of it.
const _ana = SessionPractitioner(id: 'p-ana', displayName: 'Ana Vraie', memberId: 'm-ana', linkedToMember: true);

/// The name a filmed page shows for her.
final _shown = recordingName('m-ana', 'Ana Vraie');

/// The practitioners and one room, each read waiting for [gate] while there is one.
class _Resources extends InMemorySessionResources {
  _Resources()
    : super(
        offered: (_, _) async => true,
        rooms: const {'ws-1': [SessionRoom(id: 'a', name: 'Studio A', kind: 'Studio', capacity: 12)]},
        practitioners: const {'ws-1': [_ana]},
      );

  /// Holds the next reads back until it completes; completed with an error, they fail with it.
  Completer<void>? gate;

  @override
  Future<List<SessionPractitioner>> practitioners(String workspaceId) async {
    await gate?.future;
    return super.practitioners(workspaceId);
  }
}

/// A room Ana holds, read until [fails] is set.
class _Holds implements SessionRoomReservationPort {
  bool fails = false;

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async {
    if (fails) throw TimeoutException('no answer');
    final start = from.add(const Duration(days: 1, hours: 10));
    final end = start.add(const Duration(hours: 1));
    return [
      RoomHold(
        roomId: 'a',
        room: 'Studio A',
        heldFrom: start,
        heldUntil: end,
        details: RoomHoldDetails(
          reservationId: 'r',
          state: RoomReservationState.reserved,
          purpose: null,
          startsAt: start,
          endsAt: end,
          practitionerId: 'p-ana',
          practitioner: 'Ana Vraie',
        ),
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A week with no class in it.
class _NoClasses implements SessionPlanReader {
  const _NoClasses();

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async =>
      const [];
}

/// The class directory with one class of Ana's, each read answering when the test says so.
class _Directory implements ClassDirectory {
  /// The reads begun, in order.
  final reads = <Completer<void>>[];

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    final gate = Completer<void>();
    reads.add(gate);
    await gate.future;
    final start = kTestNow.add(const Duration(days: 1));
    return ClassFeed(enabled: true, items: [
      ClassListing(
        id: 'c',
        workspace: 'ws-1',
        service: 'Yoga',
        start: start,
        end: start.add(const Duration(hours: 1)),
        capacity: 5,
        left: 2,
        teacher: 'Ana Vraie',
        practitioner: 'p-ana',
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every feature but the filming, which [filming] switches, for somebody who may do everything.
List<Override> _everythingBut(RecordingOverride filming) => [
  filming.override,
  enabledFeaturesSyncProvider.overrideWithValue(
    WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
  ),
  myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
];

/// Opens [page] over [resources] with every feature but the filming, which [filming] switches.
Future<void> _open(
  WidgetTester tester,
  Widget page, {
  required RecordingOverride filming,
  required _Resources resources,
  _Directory? directory,
}) async {
  await pumpApp(
    tester,
    Scaffold(body: page),
    size: const Size(1440, 1200),
    overrides: [
      ...standardTestOverrides(sessionResources: resources),
      ..._everythingBut(filming),
      if (directory != null) classDirectoryProvider.overrideWith((ref, _) => directory),
    ],
  );
  await _settle(tester);
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Switches filming [on] or off below the page and lets it answer.
Future<void> _turn(WidgetTester tester, RecordingOverride filming, {required bool on}) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);
  container.read(filming.filming.notifier).turn(on: on);
  await _settle(tester);
}

void main() {
  testWidgets('practitioners read before filming are gone when the read for the filmed page fails', (tester) async {
    final filming = recordingSwitch();
    final resources = _Resources();
    await _open(tester, const SessionPractitionersScreen(), filming: filming, resources: resources);
    expect(find.text('Ana Vraie'), findsOneWidget);

    final gate = resources.gate = Completer<void>();
    await _turn(tester, filming, on: true);
    expect(find.textContaining('Vraie'), findsNothing, reason: 'while it reads');
    gate.completeError(StateError('no answer'));
    await _settle(tester);
    expect(find.textContaining('Vraie'), findsNothing, reason: 'after the failure');
    expect(find.byType(ReadFailureBanner), findsWidgets);
  });

  testWidgets('when filming ends no practitioner can be opened under an invented name', (tester) async {
    final filming = recordingSwitch(start: true);
    final resources = _Resources();
    await _open(tester, const SessionPractitionersScreen(), filming: filming, resources: resources);
    expect(find.text(_shown), findsOneWidget);

    final gate = resources.gate = Completer<void>();
    await _turn(tester, filming, on: false);
    final card = find.byKey(const ValueKey('session-practitioner-open-p-ana'));
    expect(card, findsNothing, reason: 'while it reads');
    gate.completeError(StateError('no answer'));
    await _settle(tester);
    expect(card, findsNothing, reason: 'after the failure');

    resources.gate = null;
    await tester.tap(find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)).first);
    await _settle(tester);
    await tester.tap(card);
    await _settle(tester);
    final field = find.descendant(
      of: find.byKey(const ValueKey('session-practitioner-name')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(field).controller.text, 'Ana Vraie');
  });

  testWidgets('the calendar of classes drops who holds a room when the read for the filmed page fails', (tester) async {
    final filming = recordingSwitch();
    final holds = _Holds();
    await pumpBusinessCalendar(
      tester,
      query: '?board=sessions&mode=list',
      sessionResources: _Resources(),
      sessionRoomReservations: holds,
      overrides: [..._everythingBut(filming), sessionPlanReaderProvider.overrideWithValue(const _NoClasses())],
    );
    expect(find.textContaining('Ana Vraie'), findsWidgets);

    holds.fails = true;
    await _turn(tester, filming, on: true);
    expect(find.textContaining('Vraie'), findsNothing);
    expect(find.byType(ReadFailureBanner), findsWidgets);
  });

  for (final (where, page) in const [
    ('the classes a business shows in Me', ClassPublishingButton(workspace: 'ws-1')),
    ('the class directory in Me', ClassDirectoryPanel()),
  ]) {
    testWidgets('a slow answer of before filming does not come back into $where', (tester) async {
      final filming = recordingSwitch();
      final directory = _Directory();
      await _open(tester, page, filming: filming, resources: _Resources(), directory: directory);
      if (page is ClassPublishingButton) await tester.tap(find.byWidget(page));
      await _settle(tester);
      await _turn(tester, filming, on: true);
      expect(directory.reads, hasLength(2));

      directory.reads.last.complete();
      await _settle(tester);
      expect(find.textContaining(_shown), findsWidgets);
      directory.reads.first.complete();
      await _settle(tester);
      expect(find.textContaining('Vraie'), findsNothing);
      expect(find.textContaining(_shown), findsWidgets);
    });
  }
}
