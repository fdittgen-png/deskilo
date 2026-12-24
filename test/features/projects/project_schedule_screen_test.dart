// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a project's schedule over the Demo's own door: planned by hand and in the form, taken back, refused where
// somebody else changed the same task meanwhile, and handed out as a calendar file.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_project_schedule.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/presentation/project_schedule_screen.dart';
import 'package:deskilo/features/projects/providers/project_schedule_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';

/// The Demo's website with the vineyard: it starts on Wednesday 29 April 2026, today is Wednesday 13 May.
const _website = 'kessler-project-website';

/// The schedules' door, with every change it was asked for.
class _Door {
  _Door({String? ends})
    : _answers = demoProjectSchedule(
        (w, op, data) async => {
          'projects': [
            <String, Object?>{'id': _website, 'title': 'Vineyard website', 'starts': '2026-04-29', 'ends': ends},
            <String, Object?>{'id': 'empty', 'title': 'Next project', 'starts': '2026-05-18', 'ends': null},
          ],
        },
      );

  final ProjectCommand _answers;
  final changes = <(String, ProjectRow)>[];

  Future<ProjectRow> call(String w, String op, ProjectRow data) {
    if (op != 'read') changes.add((op, data));
    return _answers(w, op, data);
  }

  /// Another person makes the task [waits] wait for [first], as their own form files it.
  Future<void> linkedByAnother({required String first, required String waits}) async {
    final read = await _answers('ws-1', 'read', const {'project': _website});
    final links = [
      for (final link in read['links']! as List<ProjectRow>)
        if (link['from'] == 'website-$waits' || link['to'] == 'website-$waits') link,
    ];
    await _answers('ws-1', 'put', {
      ...await task(waits),
      'project': _website,
      'links_before': links,
      'links': [
        ...links,
        {'from': 'website-$first', 'to': 'website-$waits', 'kind': 'finish_start', 'lag': 0},
      ],
    });
  }

  /// Another person makes the task [waits] wait for [first] no longer, from the form of [first].
  Future<void> unlinkedByAnother({required String first, required String waits}) async {
    final read = await _answers('ws-1', 'read', const {'project': _website});
    final links = [
      for (final link in read['links']! as List<ProjectRow>)
        if (link['from'] == 'website-$first' || link['to'] == 'website-$first') link,
    ];
    await _answers('ws-1', 'put', {
      ...await task(first),
      'project': _website,
      'links_before': links,
      'links': [...links.where((link) => link['to'] != 'website-$waits')],
    });
  }

  /// The task [id] as the door has it now.
  Future<ProjectRow> task(String id) async =>
      ((await _answers('ws-1', 'read', const {'project': _website}))['tasks']! as List<ProjectRow>).singleWhere(
        (task) => task['id'] == 'website-$id',
      );
}

Future<_Door> _pump(
  WidgetTester tester, {
  String project = _website,
  String? ends,
  Size size = const Size(1440, 900),
  double? textScale,
  FileSaver? save,
}) async {
  final door = _Door(ends: ends);
  await pumpApp(
    tester,
    ProjectScheduleScreen(projectId: project),
    size: size,
    textScale: textScale,
    locale: const Locale('en'),
    overrides: [
      ...standardTestOverrides(),
      projectScheduleCommandProvider.overrideWithValue(door.call),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.projectSchedule}),
      if (save != null)
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          await save(bytes: bytes, fileName: fileName);
          return SavedFile(fileName);
        }),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
    ],
  );
  await tester.pumpAndSettle();
  return door;
}

void main() {
  Finder field(String name) => find.byKey(ValueKey('schedule-task-$name'));

  Future<void> save(WidgetTester tester) async {
    await press(tester, find.byKey(const ValueKey('schedule-task-save')));
  }

  testWidgets('the chart says when the project ends, what decides it and what has time', (tester) async {
    await _pump(tester, ends: '2026-06-05');
    expect(find.text('Ends Wed, May 27, 9 days before the deadline'), findsOneWidget);
    expect(boardEntryWords(tester, 'Pages and texts'), contains('Decides the end date'));
    expect(boardEntryWords(tester, 'Pages and texts'), contains('Starts after Design approved'));
    expect(boardEntryWords(tester, 'Booking of tastings'), contains('2 days to spare'));
    expect(boardEntryWords(tester, 'Agree the goals'), contains('Done'));
  });

  testWidgets('a bar carried on is filed with all its task has, moves the end, and goes back', (tester) async {
    final door = await _pump(tester);
    // from Friday 15 May to where the photos begin, on Monday 18 May, and a little into that day
    Offset start(String title) => tester.getTopLeft(boardEntry(title));
    final days = start('Photos of the vineyard').dx - start('Pages and texts').dx;
    await carry(tester, boardEntry('Pages and texts'), Offset(days * 1.1, 0));
    final (op, sent) = door.changes.single;
    expect((op, sent['title'], sent['phase'], sent['not_before']), ('put', 'Pages and texts', 'Making', '2026-05-18'));
    expect(sent['links'], hasLength(2));
    expect(find.text('Ends Thu, May 28'), findsOneWidget);

    await press(tester, find.byTooltip('Undo').first);
    expect(find.text('Ends Wed, May 27'), findsOneWidget);
    expect((await door.task('pages'))['not_before'], isNull);
  });

  testWidgets('a new task is planned in the form, and Undo takes it out again', (tester) async {
    final door = await _pump(tester);
    await pressBoardTool(tester, 'new');
    await save(tester);
    expect(find.text('Enter a whole number from 0 to 2000.'), findsOneWidget);
    expect(door.changes, isEmpty);

    await tester.enterText(field('title'), 'Newsletter');
    await tester.enterText(field('days'), '3');
    await press(tester, field('after-0'));
    await press(tester, find.text('Changes after the review').last);
    await save(tester);
    expect(field('save'), findsNothing);
    expect(boardEntryWords(tester, 'Newsletter'), contains('Starts after Changes after the review'));
    expect(find.text('Ends Mon, Jun 1'), findsOneWidget);

    await press(tester, find.byTooltip('Undo').first);
    expect(boardEntry('Newsletter'), findsNothing);
    expect(door.changes.last.$1, 'remove');
  });

  testWidgets('a task can only be made to wait for one that does not wait for it', (tester) async {
    await _pump(tester);
    await press(tester, boardEntry('Design approved'));
    expect(find.byKey(const ValueKey('schedule-task-waits-website-design')), findsOneWidget);
    await press(tester, field('after-1'));
    expect(find.text('Photos of the vineyard').hitTestable(), findsWidgets);
    expect(find.text('Changes after the review').hitTestable(), findsNothing, reason: 'it waits for this one');
  });

  testWidgets('a task taken out in its form comes back with all that waited for it', (tester) async {
    final door = await _pump(tester);
    await press(tester, boardEntry('Review with the customer'));
    await tester.ensureVisible(field('remove'));
    await press(tester, field('remove'));
    expect(boardEntry('Review with the customer'), findsNothing);
    expect(boardEntryWords(tester, 'Changes after the review'), isNot(contains('Starts after')));

    await press(tester, find.byTooltip('Undo').first);
    expect(
      boardEntryWords(tester, 'Review with the customer'),
      contains('Starts after Photos of the vineyard, Pages and texts, Booking of tastings'),
    );
    expect(boardEntryWords(tester, 'Changes after the review'), contains('Starts after Review with the customer'));
    expect((await door.task('review'))['revision'], 1);
  });

  testWidgets('a task somebody else changed meanwhile is not overwritten: theirs is shown, with the reason', (
    tester,
  ) async {
    final door = await _pump(tester);
    final theirs = await door.task('pages');
    final links = (await door.call('ws-1', 'read', const {'project': _website}))['links'];
    await door.call('ws-1', 'put', {
      ...theirs,
      'project': _website,
      'days': 8,
      'links_before': links,
      'links': <ProjectRow>[],
    });
    await carry(tester, boardEntry('Pages and texts'), const Offset(200, 0));
    expect((await door.task('pages'))['days'], 8);
    expect(find.textContaining('changed'), findsOneWidget);
    expect(boardEntryWords(tester, 'Pages and texts'), isNot(contains('Starts after')), reason: 'as they left it');
  });

  testWidgets('a link somebody else made while a form was open is still there after the form was saved', (tester) async {
    final door = await _pump(tester);
    await press(tester, boardEntry('Pages and texts'));
    await door.linkedByAnother(first: 'pages', waits: 'photos');
    await tester.enterText(field('days'), '7');
    await save(tester);
    expect(field('save'), findsNothing);
    expect((await door.task('pages'))['days'], 7);
    expect(boardEntryWords(tester, 'Photos of the vineyard'), contains('Pages and texts'));

    await press(tester, find.byTooltip('Undo').first);
    expect((await door.task('pages'))['days'], 6);
    expect(boardEntryWords(tester, 'Photos of the vineyard'), contains('Pages and texts'), reason: 'after Undo too');
  });

  testWidgets('a link somebody else took out while a form was open stays out after the form was saved', (tester) async {
    final door = await _pump(tester);
    await press(tester, boardEntry('Pages and texts'));
    await door.unlinkedByAnother(first: 'approved', waits: 'pages');
    await tester.enterText(field('title'), 'Pages');
    await save(tester);
    expect((await door.task('pages'))['title'], 'Pages');
    expect(boardEntryWords(tester, 'Pages'), isNot(contains('Starts after')));
  });

  testWidgets('a form that would close a circle over a link it did not know says so, and changes nothing', (
    tester,
  ) async {
    final door = await _pump(tester);
    await press(tester, boardEntry('Pages and texts'));
    await door.linkedByAnother(first: 'pages', waits: 'photos');
    await press(tester, field('after-1'));
    await press(tester, find.text('Photos of the vineyard').last);
    await save(tester);
    expect(find.text('They would wait for each other'), findsOneWidget);
    expect(field('save'), findsOneWidget, reason: 'what was typed is still there');
    expect((await door.task('pages'))['revision'], 1);
  });

  testWidgets('a bar carried onto a task that waits for it is refused while it is in the hand', (tester) async {
    final door = await _pump(tester);
    final from = tester.getCenter(boardEntry('Pages and texts').first);
    final hand = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 8; i++) {
      await hand.moveBy(Offset(0, (tester.getCenter(boardEntry('Review with the customer').first).dy - from.dy) / 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('They would wait for each other'), findsOneWidget);
    await hand.up();
    await tester.pumpAndSettle();
    expect(door.changes, isEmpty);
  });

  testWidgets('a project without a task invites to plan one', (tester) async {
    await _pump(tester, project: 'empty');
    expect(find.byKey(const ValueKey('project-schedule-none')), findsOneWidget);
    await pressBoardTool(tester, 'new');
    await tester.enterText(field('title'), 'Kick-off');
    await tester.enterText(field('days'), '0');
    await tester.pumpAndSettle();
    expect(field('promised'), findsOneWidget, reason: 'a milestone can be promised');
    await save(tester);
    expect(boardEntry('Kick-off'), findsOneWidget);
  });

  testWidgets('the calendar file holds every task and milestone on the days of the plan', (tester) async {
    String? text;
    await _pump(
      tester,
      save: ({required bytes, required fileName}) async {
        text = utf8.decode(bytes);
        return fileName;
      },
    );
    await pressBoardTool(tester, 'calendar-file');
    expect('BEGIN:VEVENT'.allMatches(text!), hasLength(10));
    final pages = text!.split('BEGIN:VEVENT').singleWhere((event) => event.contains('SUMMARY:Pages and texts'));
    expect(pages, contains('DTSTART;VALUE=DATE:20260515'));
    expect(pages, contains('DTEND;VALUE=DATE:20260523'));
    expect(pages, contains('Vineyard website'), reason: 'whose task it is, among everything else');
  });

  group('on a phone', () {
    setUpAll(loadRealFonts);

    for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (390.0, 1.3)]) {
      testWidgets('the plan is told task by task at $width px, text ×$scale', (tester) async {
        await _pump(tester, size: Size(width, 780), textScale: scale);
        expect(boardEntry('Pages and texts'), findsNothing, reason: 'lines, not bars');
        expect(find.text('Pages and texts'), findsOneWidget);
        expect(guardProblems(tester, width: width), isEmpty);
      });
    }
  });
}
