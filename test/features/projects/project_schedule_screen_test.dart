// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a project's schedule over the Demo's own door: planned by hand and in the form, taken back, refused where
// somebody else changed the same task meanwhile, and handed out as a calendar file. By mouse, finger and keyboard, on a
// phone too; and its address while the function is off, through the whole app.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_project_schedule.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/presentation/project_schedule_screen.dart';
import 'package:deskilo/features/projects/providers/project_schedule_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  /// The milestones of the project, as the server answers them beside its tasks.
  List<ProjectRow> marks = const [];
  final changes = <(String, ProjectRow)>[];

  Future<ProjectRow> call(String w, String op, ProjectRow data) {
    if (op != 'read') changes.add((op, data));
    return _answers(w, op, data).then((read) => marks.isEmpty || op != 'read' ? read : {...read, 'milestones': marks});
  }

  /// Another person makes the task [waits] wait for [first], as their own form files it: by a link of [kind].
  Future<void> linkedByAnother({required String first, required String waits, String kind = 'finish_start'}) async {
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
        {'from': 'website-$first', 'to': 'website-$waits', 'kind': kind, 'lag': 0},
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
  List<ProjectRow> marks = const [],
}) async {
  final door = _Door(ends: ends)..marks = marks;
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

/// How wide a day of the chart is: the photos begin three days after the pages.
double _day(WidgetTester tester) =>
    (tester.getTopLeft(boardEntry('Photos of the vineyard')).dx - tester.getTopLeft(boardEntry('Pages and texts')).dx) / 3;

/// Takes hold at [from] with [kind] of pointer, after a [hold] moves by [by] in steps, and lets go.
Future<void> _pull(
  WidgetTester tester,
  Offset from,
  Offset by, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
  Duration hold = const Duration(milliseconds: 20),
}) async {
  final hand = await tester.startGesture(from, kind: kind);
  await tester.pump(hold);
  for (var i = 1; i <= 8; i++) {
    await hand.moveBy(by / 8);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await hand.up();
  await _rest(tester);
}

/// Presses [keys] together, the last one last, and waits for what they do.
Future<void> _keys(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
  final held = keys.sublist(0, keys.length - 1);
  for (final key in held) {
    await tester.sendKeyDownEvent(key);
  }
  await tester.sendKeyEvent(keys.last);
  for (final key in held.reversed) {
    await tester.sendKeyUpEvent(key);
  }
  await _rest(tester);
}

/// Goes by Tab to the chart, where the keyboard is at the task of today.
Future<void> _toBoard(WidgetTester tester) async {
  for (var i = 0; i < 30 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
    await _keys(tester, [LogicalKeyboardKey.tab]);
  }
}

/// Waits until a change is filed, read again and drawn.
Future<void> _rest(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  Finder field(String name) => find.byKey(ValueKey('schedule-task-$name'));

  Future<void> save(WidgetTester tester) async {
    await press(tester, find.byKey(const ValueKey('schedule-task-save')));
  }

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the milestones stand on their day and change no plan', (tester) async {
      await _pump(
        tester,
        size: size,
        marks: const [
          {'id': 'm-1', 'title': 'Texts agreed', 'due': '2026-05-12', 'state': 'planned'},
          {'id': 'm-2', 'title': 'Some day', 'state': 'planned'},
        ],
      );
      expect(find.textContaining('Texts agreed'), findsOneWidget);
      expect(find.textContaining('Some day'), findsNothing, reason: 'it has no day');
      expect(find.byTooltip('Texts agreed'), name == 'wide' ? findsOneWidget : findsNothing);
    });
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

  testWidgets('a bar pulled at its end takes longer, and what waits for it moves along', (tester) async {
    final door = await _pump(tester);
    final day = _day(tester), pages = tester.getTopLeft(boardEntry('Pages and texts')).dx;
    // to Friday 15 May, so what waited for Thursday waits for Monday
    await _pull(tester, tester.getRect(boardEntry('Design')).centerRight - const Offset(2, 0), Offset(2 * day, 0));
    final (op, sent) = door.changes.single;
    expect((op, sent['title'], sent['days'], sent['not_before']), ('put', 'Design', 7, null));
    expect(tester.getTopLeft(boardEntry('Pages and texts')).dx - pages, moreOrLessEquals(3 * day, epsilon: 1));
    expect(find.text('Ends Thu, May 28'), findsOneWidget);
  });

  testWidgets('a finger that holds a bar carries it, one that only wipes over it does not', (tester) async {
    final door = await _pump(tester);
    final by = Offset(4 * _day(tester), 0), design = tester.getCenter(boardEntry('Design'));
    await _pull(tester, design, const Offset(0, -40), kind: PointerDeviceKind.touch);
    expect(door.changes, isEmpty);

    await _pull(
      tester,
      tester.getCenter(boardEntry('Design')),
      by,
      kind: PointerDeviceKind.touch,
      hold: const Duration(milliseconds: 600),
    );
    final (op, sent) = door.changes.single;
    expect((op, sent['title'], sent['days'], sent['not_before']), ('put', 'Design', 5, '2026-05-11'));
    expect(find.text('Ends Thu, May 28'), findsOneWidget);
  });

  testWidgets('a finger pulls at the end of the bar it chose, and of no other', (tester) async {
    final door = await _pump(tester);
    final design = boardEntry('Design'), by = Offset(2 * _day(tester), 0);
    Future<void> pullsItsEnd() => _pull(
      tester,
      tester.getRect(design).centerRight - const Offset(2, 0),
      by,
      kind: PointerDeviceKind.touch,
    );
    await pullsItsEnd();
    expect(door.changes, isEmpty, reason: 'a wipe over a bar nobody chose');

    await _pull(
      tester,
      tester.getCenter(design),
      Offset.zero,
      kind: PointerDeviceKind.touch,
      hold: const Duration(milliseconds: 600),
    );
    expect(door.changes, isEmpty, reason: 'held and let go where it was: it is chosen');
    await pullsItsEnd();
    final (op, sent) = door.changes.single;
    expect((op, sent['title'], sent['days'], sent['not_before']), ('put', 'Design', 7, null));
    expect(find.text('Ends Thu, May 28'), findsOneWidget);
  });

  testWidgets('the keyboard alone makes a task longer', (tester) async {
    final door = await _pump(tester);
    await _toBoard(tester);
    await _keys(tester, [LogicalKeyboardKey.space]);
    await _keys(tester, [LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.arrowRight]);
    await _keys(tester, [LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.arrowRight]);
    await _keys(tester, [LogicalKeyboardKey.enter]);
    final (op, sent) = door.changes.single;
    expect((op, sent['title'], sent['days'], sent['not_before']), ('put', 'Design', 7, null));
    expect(find.text('Ends Thu, May 28'), findsOneWidget);
  });

  /// Each hand carries the pages onto the row of the photos above them.
  Offset ontoThePhotos(WidgetTester tester) => Offset(
    0,
    tester.getCenter(boardEntry('Photos of the vineyard')).dy - tester.getCenter(boardEntry('Pages and texts')).dy,
  );
  final hands = <String, Future<void> Function(WidgetTester tester)>{
    'a mouse': (tester) => _pull(tester, tester.getCenter(boardEntry('Pages and texts')), ontoThePhotos(tester)),
    'a finger': (tester) => _pull(
      tester,
      tester.getCenter(boardEntry('Pages and texts')),
      ontoThePhotos(tester),
      kind: PointerDeviceKind.touch,
      hold: const Duration(milliseconds: 600),
    ),
    'the keyboard': (tester) async {
      await _toBoard(tester);
      // from the task of today past its milestone
      for (final key in const [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.enter,
      ]) {
        await _keys(tester, [key]);
      }
    },
  };
  for (final MapEntry(key: hand, value: carries) in hands.entries) {
    testWidgets('$hand makes a task wait for the one it is carried onto, and Undo lets it go', (tester) async {
      final door = await _pump(tester);
      expect(boardEntryWords(tester, 'Pages and texts'), isNot(contains('Photos of the vineyard')));
      await carries(tester);
      final (op, sent) = door.changes.single;
      expect((op, sent['title']), ('put', 'Pages and texts'));
      expect(
        [for (final link in sent['links']! as List<ProjectRow>) (link['from'], link['to'])],
        contains(('website-photos', 'website-pages')),
      );
      expect(boardEntryWords(tester, 'Pages and texts'), contains('Photos of the vineyard'));

      await press(tester, find.byTooltip('Undo').first);
      expect(boardEntryWords(tester, 'Pages and texts'), isNot(contains('Photos of the vineyard')));
    });
  }

  testWidgets('the keyboard alone moves a bar', (tester) async {
    final door = await _pump(tester);
    await _toBoard(tester);
    // from the task of today past its milestone
    await _keys(tester, [LogicalKeyboardKey.arrowDown]);
    await _keys(tester, [LogicalKeyboardKey.arrowDown]);
    await _keys(tester, [LogicalKeyboardKey.space]);
    await _keys(tester, [LogicalKeyboardKey.arrowRight]);
    expect(door.changes, isEmpty, reason: 'still in the hand');
    await _keys(tester, [LogicalKeyboardKey.enter]);
    expect((door.changes.single.$2['title'], door.changes.single.$2['not_before']), ('Pages and texts', '2026-05-16'));
    expect(find.text('Ends Thu, May 28'), findsOneWidget, reason: 'a Saturday is no working day: it begins on Monday');
  });

  testWidgets('the keys for Undo and Redo go over what a hand did and what a form did', (tester) async {
    final door = await _pump(tester);
    const undo = [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.keyZ];
    const redo = [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.keyZ];
    Future<(Object?, Object?)> pages() async {
      final task = await door.task('pages');
      return (task['not_before'], task['days']);
    }

    await _pull(tester, tester.getCenter(boardEntry('Pages and texts')), Offset(3.3 * _day(tester), 0));
    await press(tester, boardEntry('Pages and texts'));
    await tester.enterText(field('days'), '7');
    await save(tester);
    expect(await pages(), ('2026-05-18', 7));

    await _keys(tester, undo);
    expect(await pages(), ('2026-05-18', 6));
    await _keys(tester, undo);
    expect(await pages(), (null, 6));
    expect(find.text('Ends Wed, May 27'), findsOneWidget);
    await _keys(tester, redo);
    expect(await pages(), ('2026-05-18', 6));
    await _keys(tester, redo);
    expect(await pages(), ('2026-05-18', 7));
    expect(find.text('Ends Fri, May 29'), findsOneWidget);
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

  testWidgets('a kind of link this app does not know is told of over the chart, and a change keeps it', (tester) async {
    final door = await _pump(tester);
    final note = find.byKey(const ValueKey('project-schedule-links-unread'));
    expect(note, findsNothing);
    await door.linkedByAnother(first: 'pages', waits: 'photos', kind: 'someday');
    await press(tester, boardEntry('Pages and texts'));
    await tester.enterText(field('title'), 'Pages');
    await save(tester);
    expect(note, findsOneWidget);
    expect(boardEntry('Pages'), findsWidgets);
    final links = (await door('ws-1', 'read', const {'project': _website}))['links']! as List<ProjectRow>;
    expect(links.map((link) => link['kind']), contains('someday'));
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

  testWidgets('its address opens the projects and says why while the function is off', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final door = _Door();
    const off = WorkspaceFeature.projectSchedule;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(
              featureFlags: {for (final feature in WorkspaceFeature.values) feature.name: feature != off},
            ),
          ),
          enabledFeaturesSyncProvider.overrideWithValue(
            effectiveFeatures(WorkspaceFeature.values.toSet().difference({off})),
          ),
          projectScheduleCommandProvider.overrideWithValue(door.call),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = 'en'),
        ],
        child: const DeskiloApp(),
      ),
    );
    await _rest(tester);
    final router = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider)
      ..go('/money/projects/$_website/schedule');
    await _rest(tester);
    expect(currentRouteOf(router).path, '/money/projects', reason: 'the page it hangs under, which is on');
    expect(find.text('Project schedule is switched off in Test Space.'), findsOneWidget);
    expect(find.byType(ProjectScheduleScreen), findsNothing);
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

    for (final scale in [1.0, 2.0]) {
      testWidgets('a line opens the form of its task, and the list says the new end, text ×$scale', (tester) async {
        final door = await _pump(tester, size: const Size(390, 780), textScale: scale);
        expect(find.text('Ends Wed, May 27'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Pages and texts'), 200, scrollable: find.byType(Scrollable).last);
        await press(tester, find.text('Pages and texts'));
        await tester.enterText(field('days'), '8');
        await _rest(tester);
        expect(guardProblems(tester, width: 390), isEmpty);
        await tester.ensureVisible(field('save'));
        await save(tester);
        expect(field('save'), findsNothing);
        expect((await door.task('pages'))['days'], 8);
        expect(find.text('Ends Fri, May 29'), findsOneWidget);
        expect(guardProblems(tester, width: 390), isEmpty);
      });
    }
  });
}
