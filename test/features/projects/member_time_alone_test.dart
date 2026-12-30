// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who works alone puts themselves on a project of theirs on the page Time and records their time there. Whoever may
// not invoice reads what they read before.
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'member_time_alone_fixture.dart';
import 'projects_fixture.dart';

/// A project that was closed.
ProjectRow _closed(String id) => {...project(id: id, title: 'Old site'), 'closed_on': '2026-12-01'};

/// What a connection that is not there answers.
final _offline = Exception('SocketException: Connection reset by peer');

void main() {
  testWidgets('an owner alone adds themselves at 95.00 and saves a time without leaving the page', (tester) async {
    final door = KeepingDoor(projects: [project()]);
    await pumpTime(tester, door);
    await press(tester, 'member-time-add-me-p-1');
    await saveRate(tester, '95.00');
    final added = door.callsOf('add').single.$2;
    expect((added['kind'], added['project'], added['worker'], added['sell']), ('Partner', 'p-1', me.id, '95.00'));
    await press(tester, 'member-time-add');
    await fillTime(tester);
    await press(tester, 'member-time-save');
    expect(door.entries.where((e) => e['kind'] == 'Time').single['minutes'], 90);
    expect(find.text('Drew the plan'), findsOneWidget);
  });

  testWidgets('an empty rate, a zero and a text are refused at the field, and nothing is asked', (tester) async {
    final door = KeepingDoor(projects: [project()]);
    await pumpTime(tester, door);
    await press(tester, 'member-time-add-me-p-1');
    await saveRate(tester, '');
    expect(find.text(en.projectsRequired), findsOneWidget);
    await saveRate(tester, '0');
    expect(find.text(en.projectsRequired), findsNothing);
    expect(find.text('0'), findsOneWidget, reason: 'what was typed stays');
    await saveRate(tester, 'a lot');
    expect(k('project-team-rate-field'), findsOneWidget, reason: 'the form is open still');
    expect(door.callsOf('add'), isEmpty);
  });

  testWidgets('a double press opens one form and adds once', (tester) async {
    final door = KeepingDoor(projects: [project()]);
    await pumpTime(tester, door);
    await tester.tap(k('member-time-add-me-p-1'));
    await tester.tap(k('member-time-add-me-p-1'), warnIfMissed: false);
    await settle(tester);
    expect(k('project-team-rate-field'), findsOneWidget);
    await tester.enterText(k('project-team-rate-field'), '95');
    await tester.tap(k('project-team-rate-save'));
    await tester.tap(k('project-team-rate-save'), warnIfMissed: false);
    await settle(tester);
    expect(door.callsOf('add'), hasLength(1));
    expect(k('member-time-add'), findsOneWidget);
  });

  testWidgets('without a project a new one is made, and the page offers it', (tester) async {
    final door = KeepingDoor(projects: []);
    await pumpTime(tester, door);
    expect(find.text(en.memberTimeNoneOpen), findsOneWidget);
    await press(tester, 'member-time-new-project');
    await tester.enterText(
      find.descendant(of: k('project-field-label'), matching: find.byType(EditableText)),
      'New shop window',
    );
    await press(tester, 'project-field-customer');
    await tester.tap(find.text('Atelier Lumi').last);
    await settle(tester);
    await press(tester, 'project-editor-save');
    final made = door.projects.single;
    expect(made['title'], 'New shop window');
    expect(find.text('New shop window'), findsOneWidget);
    await press(tester, 'member-time-add-me-${made['id']}');
    await saveRate(tester, '95');
    expect(k('member-time-add'), findsOneWidget);
  });

  testWidgets('only closed projects: a new one is offered and none of the closed ones', (tester) async {
    final door = KeepingDoor(projects: [_closed('p-1'), _closed('p-2')], entries: [place(95)]);
    await pumpTime(tester, door);
    expect(k('member-time-all-closed'), findsOneWidget);
    expect(k('member-time-new-project'), findsOneWidget);
    expect(find.text(en.memberTimeAddMe), findsNothing);
  });

  testWidgets('a project that was closed meanwhile is refused in words, and the rate stays', (tester) async {
    final door = KeepingDoor(projects: [project()]);
    await pumpTime(tester, door);
    await press(tester, 'member-time-add-me-p-1');
    door.close('p-1');
    await saveRate(tester, '95.00');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    expect(find.text('95.00'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    expect(door.entries, isEmpty);
  });

  testWidgets('a lost answer keeps the rate, and the next press adds once', (tester) async {
    final door = KeepingDoor(projects: [project()]);
    await pumpTime(tester, door);
    await press(tester, 'member-time-add-me-p-1');
    door.failures['add'] = _offline;
    await saveRate(tester, '95.00');
    expect(find.text(en.projectsNoAnswer), findsOneWidget);
    door.failures.clear();
    await press(tester, 'project-team-rate-save');
    final ids = {for (final (_, data) in door.callsOf('add')) data['id']};
    expect(ids, hasLength(1), reason: 'the same request again');
    expect(door.entries, hasLength(1));
  });

  testWidgets('projects that could not be read are asked for again, and nobody says there is none', (tester) async {
    final door = KeepingDoor(projects: [project()])..failures['projects'] = _offline;
    await pumpTime(tester, door);
    expect(k('member-time-projects-retry'), findsOneWidget);
    expect(find.text(en.memberTimeNoneOpen), findsNothing);
    expect(find.text(en.memberTimeNoProject), findsNothing);
    expect(k('member-time-new-project'), findsNothing);
    door.failures.clear();
    await press(tester, 'member-time-projects-retry');
    expect(k('member-time-add-me-p-1'), findsOneWidget);
  });

  testWidgets('without the right to invoice, or without projects, the page says what it said', (tester) async {
    Future<void> says({
      Set<WorkspacePermission> permissions = const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.recordProjectTime,
      },
      Set<WorkspaceFeature> features = const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.projectTime},
    }) async {
      final door = KeepingDoor(projects: [project()]);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpTime(tester, door, permissions: permissions, features: features);
      expect(find.text(en.memberTimeNoProjectHow), findsOneWidget);
      expect(find.text(en.memberTimeAddMe), findsNothing);
      expect(door.callsOf('projects'), isEmpty, reason: 'they may not read them');
    }

    await says(permissions: const {WorkspacePermission.recordProjectTime});
    await says(features: const {WorkspaceFeature.projectTime});
  });

  for (final width in [390.0, 1440.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('it fits ${width.toInt()} px in large text, ${brightness.name}', (tester) async {
        final size = Size(width, 900);
        await pumpTime(
          tester,
          KeepingDoor(projects: [project(title: 'Extension of the workshop with a new entrance')]),
          size: size,
          text: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        await press(tester, 'member-time-add-me-p-1');
        await saveRate(tester, '');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpTime(tester, KeepingDoor(projects: []), size: size, text: 2, brightness: brightness);
        expect(k('member-time-new-project'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
