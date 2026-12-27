// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of a new teacher shows who is here already: a teacher is opened, and a member gets the sheet for themselves.
import 'dart:async';

import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/features/sessions/presentation/practitioner_hours_fields.dart';
import 'package:deskilo/features/sessions/presentation/session_practitioners_screen.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _teacher =
    PersonHit(kind: PersonHitKind.teacher, id: 'p-mila', name: 'Mila Soler', reason: 'name', strength: PersonHitStrength.nameOnly);
const _member =
    PersonHit(kind: PersonHitKind.member, id: 'm-ana', name: 'Ana Ruiz', reason: 'name', strength: PersonHitStrength.nameOnly);

void main() {
  late InMemorySessionResources resources;
  late InMemoryPractitionerEngagements engagements;
  late RecordedSamePerson port;

  /// The teachers' page with Mila, and the sheet of a new one open.
  Future<void> open(
    WidgetTester tester, {
    Set<WorkspacePermission> rights = const {WorkspacePermission.manageServices, WorkspacePermission.manageMembers},
  }) async {
    port = RecordedSamePerson();
    engagements = InMemoryPractitionerEngagements();
    resources = InMemorySessionResources(
      engagements: engagements,
      offered: (_, _) async => true,
      activeMembers: (_) async => {'m-ana'},
      practitioners: {
        'ws-1': [const SessionPractitioner(id: 'p-mila', displayName: 'Mila Soler', publicLines: 'Yoga')],
      },
    );
    await pumpApp(
      tester,
      const SessionPractitionersScreen(),
      size: const Size(800, 4000),
      overrides: [
        ...standardTestOverrides(sessionResources: resources),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        myPermissionsProvider.overrideWithValue(rights),
        samePersonPortProvider.overrideWithValue(port),
      ],
    );
    await tester.pumpAndSettle();
    await pressKey(tester, 'session-practitioner-add');
    expect(find.byType(PractitionerHoursFields), findsOneWidget);
  }

  Future<List<SessionPractitioner>> teachers() => resources.practitioners('ws-1');

  testWidgets('a teacher who is here is opened, and no second one is made', (tester) async {
    await open(tester);
    port.hits = const [_teacher];
    await leaveField(tester, 'session-practitioner-name', 'Mila Soler');
    expect(port.asked.single.toWire(), {'name': 'Mila Soler', 'party': 'person'});
    expect(_key('already-here-other-p-mila'), findsNothing);
    await pressKey(tester, 'already-here-take-p-mila');
    // her own sheet, with what stands in it
    expect(find.text('Yoga'), findsOneWidget);
    await pressKey(tester, 'session-practitioner-save');
    expect(await teachers(), hasLength(1));
  });

  testWidgets('a member who is here gets the sheet for themselves, with what was typed, and is linked', (tester) async {
    await open(tester);
    port.hits = const [_member];
    await leaveField(tester, 'session-practitioner-lines', 'Pilates');
    await leaveField(tester, 'session-practitioner-name', 'Ana Ruiz');
    await pressKey(tester, 'already-here-take-m-ana');
    expect(find.text('Pilates'), findsOneWidget);
    await leaveField(tester, 'session-practitioner-name', 'Ana R.');
    expect(_key('already-here-m-ana'), findsNothing);
    await pressKey(tester, 'session-practitioner-save');
    final made = (await teachers()).singleWhere((p) => p.id != 'p-mila');
    expect((made.displayName, made.publicLines, made.memberId), ('Ana R.', 'Pilates', 'm-ana'));
    expect(port.told, isEmpty);
  });

  testWidgets('an engagement added before the member is taken goes along, and is saved with them', (tester) async {
    await open(tester);
    await pressKey(tester, 'practitioner-engagement-add');
    await pressKey(tester, 'practitioner-engagement-kind-owner');
    await pressKey(tester, 'practitioner-engagement-confirm');
    port.hits = const [_member];
    await leaveField(tester, 'session-practitioner-name', 'Ana Ruiz');
    await pressKey(tester, 'already-here-take-m-ana');
    expect(_key('practitioner-engagement-added-0'), findsOneWidget);
    await pressKey(tester, 'session-practitioner-save');
    final made = (await teachers()).singleWhere((p) => p.id != 'p-mila');
    expect(made.memberId, 'm-ana');
    expect((await engagements.engagements('ws-1', made.id)).map((e) => e.kind), [EngagementKind.owner]);
  });

  testWidgets('a member is only named to who may not link them', (tester) async {
    await open(tester, rights: const {WorkspacePermission.manageServices});
    port.hits = const [_member];
    await leaveField(tester, 'session-practitioner-name', 'Ana Ruiz');
    expect(_key('already-here-m-ana'), findsOneWidget);
    expect(_key('already-here-take-m-ana'), findsNothing);
  });

  testWidgets('a member who teaches already is only named, and so is somebody who works for a company here', (tester) async {
    await open(tester);
    port.hits = const [
      PersonHit(kind: PersonHitKind.member, id: 'm-ana', name: 'Ana Ruiz', roles: {'teacher'}),
      PersonHit(kind: PersonHitKind.supplier, id: 's-1', name: 'Ruiz SL', relation: PersonHitRelation.worksFor),
    ];
    await leaveField(tester, 'session-practitioner-name', 'Ana Ruiz');
    for (final id in ['m-ana', 's-1']) {
      expect(_key('already-here-$id'), findsOneWidget);
      expect(_key('already-here-take-$id'), findsNothing);
    }
    expect(_key('already-here-other-s-1'), findsNothing);
  });

  testWidgets('"It is somebody else" is written for the new teacher, again with the same request id', (tester) async {
    await open(tester);
    port
      ..hits = const [PersonHit(kind: PersonHitKind.member, id: 'm-ana', name: 'Ana Ruiz', strength: PersonHitStrength.couldBe)]
      ..tellFailures = 1;
    await leaveField(tester, 'session-practitioner-name', 'Ana Ruiz');
    await pressKey(tester, 'already-here-other-m-ana');
    await pressKey(tester, 'session-practitioner-save');
    final made = (await teachers()).singleWhere((p) => p.id != 'p-mila');
    expect(made.memberId, isNull);
    expect(port.told.map((t) => (t.kind, t.id, t.others.single)).toSet(), {(PersonHitKind.teacher, made.id, 'm-ana')});
    expect(port.told, hasLength(2));
    expect(port.told.map((t) => t.requestId).toSet(), hasLength(1));
  });

  testWidgets('no hit, a failed question and a late answer say nothing, and saving goes on', (tester) async {
    await open(tester);
    await leaveField(tester, 'session-practitioner-name', 'Lea');
    expect(port.asked, hasLength(1));
    port
      ..fails = true
      ..hits = const [_member];
    await leaveField(tester, 'session-practitioner-name', 'Lea B');
    expect(tester.takeException(), isNull);
    port.fails = false;
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await leaveField(tester, 'session-practitioner-name', 'Lea Bo');
    port.hits = const [];
    await leaveField(tester, 'session-practitioner-name', 'Lea Bon');
    late.complete((hits: const [_member], more: false));
    await tester.pumpAndSettle();
    expect(_key('already-here-m-ana'), findsNothing);
    await pressKey(tester, 'session-practitioner-save');
    expect((await teachers()).map((p) => p.displayName), contains('Lea Bon'));
  });
}
