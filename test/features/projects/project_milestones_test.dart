// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reaches openProjectMilestone, openProjectMilestoneReached, confirmProjectMilestoneRemoval and openProjectEntryMilestone.
//
// The milestones of a project on its page: read, made, achieved, accepted, invoiced and put aside, on a wide page and on a
// phone, with larger letters and in German, and what is said when somebody else was faster.
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/presentation/project_invoice_lines.dart';
import 'package:deskilo/features/projects/providers/project_milestone_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _p = 'studio-project-open-house';
const _plan = 'open-house-milestone-plan', _workshop = 'open-house-milestone-workshop', _day = 'open-house-milestone-day';
// from 1024 on the page stands beside the list, in a pane too narrow for the table
const _wide = Size(768, 1400), _phone = Size(390, 1400), _beside = Size(1440, 1400);

/// The Demo's book, in which the open house has its three milestones.
class _Door extends FakeProjectDoor {
  _Door() : super(projects: [], entries: []);

  /// Whether the milestones cannot be read.
  bool down = false;

  final server = demoProjects(() => throw StateError('no sales'), () => throw StateError('no purchases'));
  late final milestones = demoProjectMilestoneDoor(server);

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    calls.add((op, data));
    if (down && op == 'milestones') throw Exception('no connection');
    return answers[op] ?? await server(w, op, data);
  }

  /// The change [op] of the milestone [id] by somebody else.
  Future<void> elsewhere(String op, String id, ProjectRow data) async {
    await milestones(ws, op, {'id': id, ...data});
  }
}

/// Opens the open house at its milestones.
Future<_Door> _open(
  WidgetTester tester, {
  Size size = _wide,
  bool on = true,
  String part = 'milestones',
  _Door? door,
  Locale locale = const Locale('en'),
}) async {
  final shown = door ?? _Door();
  await pumpProjects(
    tester,
    shown,
    at: '${Routes.moneyProjects}/$_p?part=$part',
    size: size,
    locale: locale,
    features: {
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.serviceCategories,
      if (on) WorkspaceFeature.projectMilestones,
    },
    more: [projectMilestoneCommandProvider.overrideWithValue(shown.milestones)],
  );
  return shown;
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses what has the key [key], brought into sight first.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await settle(tester);
}

/// Chooses [action] in the menu of the milestone [id].
Future<void> _choose(WidgetTester tester, String id, String action) async {
  await _press(tester, 'milestone-menu-$id');
  await _press(tester, 'milestone-$id-$action');
}

/// Types [text] into the field with the key [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);
  await settle(tester);
}

void main() {
  for (final (name, size) in [('wide', _wide), ('phone', _phone), ('beside', _beside)]) {
    testWidgets('$name: each milestone with its day, its share, its price and its state', (tester) async {
      await _open(tester, size: size);
      expect(find.text('Rooms planned'), findsOneWidget);
      expect(find.text('First workshop'), findsOneWidget);
      expect(find.textContaining('30%'), findsOneWidget);
      expect(find.textContaining('€2,160'), findsOneWidget);
      expect(find.text('Achieved'), findsOneWidget);
      expect(find.text('Planned'), findsNWidgets(2));
      expect(find.byType(Table), name == 'wide' ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: achieved with a price, it is ready to invoice, and the selection has its line ticked', (
      tester,
    ) async {
      await _open(tester, size: size);
      await _press(tester, 'milestone-achieve-$_workshop');
      await _press(tester, 'milestone-reach-save');
      expect(find.text('Ready to invoice'), findsOneWidget);
      await _press(tester, 'milestone-review-$_workshop');
      final lines = tester.widgetList<ProjectChoiceLine>(find.byType(ProjectChoiceLine));
      expect([for (final l in lines) if (l.ticked) l.entry.label], ['First workshop']);
      expect(lines.length, greaterThan(1), reason: 'the other work is offered, without a tick');
      expect(find.text('Without a milestone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('larger letters on a phone fit, and so does German', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await AppLocalizations.delegate.load(const Locale('de'));
    await _open(tester, size: const Size(390, 1800), locale: const Locale('de'));
    expect(find.text('Meilensteine'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _press(tester, 'milestone-add');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new one: what is wrong is said before it is sent, and the line shows its share', (tester) async {
    final door = await _open(tester);
    await _press(tester, 'milestone-add');
    await _type(tester, 'milestone-weight', '1001');
    await _press(tester, 'milestone-save');
    expect(find.text('Whole number from 1 to 1000'), findsOneWidget);
    await _type(tester, 'milestone-title', 'Photos');
    await _type(tester, 'milestone-weight', '100');
    expect(find.text('50% of the project'), findsOneWidget);
    await _press(tester, 'milestone-save');
    expect(find.text('Photos'), findsOneWidget);
    expect(await door.server(ws, 'overview', {'project': _p}), containsPair('percent', 10));
  });

  testWidgets('a price set later says how many hours it holds now', (tester) async {
    final door = _Door();
    await door.server(ws, 'set_milestone', {'id': 'open-house-plan', 'project': _p, 'milestone': _day});
    await _open(tester, door: door);
    await _choose(tester, _day, 'edit');
    await _type(tester, 'milestone-amount', '500');
    await _press(tester, 'milestone-save');
    expect(find.textContaining('no longer billable'), findsOneWidget);
  });

  testWidgets('the acceptance is written down with a name, and it can be opened again', (tester) async {
    await _open(tester);
    await _press(tester, 'milestone-achieve-$_day');
    await _press(tester, 'milestone-reach-save');
    expect(find.text('Awaiting acceptance'), findsOneWidget);
    await _press(tester, 'milestone-accept-$_day');
    await _type(tester, 'milestone-accepted-by', 'Ms Lumi');
    await _press(tester, 'milestone-reach-save');
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.textContaining('Ms Lumi'), findsOneWidget);
    await _choose(tester, _day, 'reopen');
    expect(find.text('Planned'), findsNWidgets(2));
  });

  testWidgets('somebody else changed it: what was typed stays, and the new state can be read', (tester) async {
    final door = await _open(tester);
    await _choose(tester, _workshop, 'edit');
    await _type(tester, 'milestone-title', 'My words');
    await door.elsewhere('save', _workshop, {'title': 'Their words', 'expected_revision': 1});
    await _press(tester, 'milestone-save');
    expect(find.text('My words'), findsOneWidget);
    expect(find.textContaining('Somebody else changed'), findsOneWidget);
    await _press(tester, 'milestone-read-again');
    expect(find.text('My words'), findsNothing);
    expect(find.text('Their words'), findsWidgets);
    await _press(tester, 'milestone-save');
    expect(_key('milestone-save'), findsNothing);
  });

  testWidgets('the new state that cannot be read says so, what was typed stays, and it can be asked again', (tester) async {
    final door = await _open(tester);
    await _choose(tester, _workshop, 'edit');
    await _type(tester, 'milestone-title', 'My words');
    await door.elsewhere('save', _workshop, {'title': 'Their words', 'expected_revision': 1});
    await _press(tester, 'milestone-save');
    door.down = true;
    await _press(tester, 'milestone-read-again');
    expect(_key('milestone-read-again-problem'), findsOneWidget);
    expect(find.text('My words'), findsOneWidget);
    door.down = false;
    await _press(tester, 'milestone-read-again');
    expect(_key('milestone-read-again-problem'), findsNothing);
    expect(find.text('Their words'), findsWidgets);
  });

  testWidgets('while its line is invoiced, the price and the acceptance are closed with the reason', (tester) async {
    final door = _Door();
    door.answers['milestones'] = {
      'milestones': [
        {
          'id': _workshop, 'title': 'First workshop', 'weight': 30, 'amount': 2160, 'needs_acceptance': false,
          'state': 'achieved', 'achieved_on': '2026-01-05', 'revision': 2,
          'line': {'id': 'l-1', 'state': 'invoiced', 'draft': 'd-1'},
        },
      ],
    };
    await _open(tester, door: door);
    expect(find.text('Invoiced'), findsOneWidget);
    await _choose(tester, _workshop, 'edit');
    expect(find.textContaining('invoiced: the price'), findsOneWidget);
    expect(_key('milestone-amount'), findsNothing);
  });

  testWidgets('put aside, it stands behind the filter; one nobody used can be removed', (tester) async {
    await _open(tester);
    await _choose(tester, _plan, 'archive');
    expect(find.text('Rooms planned'), findsNothing);
    await _press(tester, 'milestones-archived');
    expect(find.text('Rooms planned'), findsOneWidget);
    await _choose(tester, _workshop, 'remove');
    await _press(tester, 'milestone-remove-confirm');
    expect(find.text('First workshop'), findsNothing);
  });

  testWidgets('an empty page says what a milestone is for and offers the first one', (tester) async {
    final door = _Door()..answers['milestones'] = {'milestones': <ProjectRow>[]};
    await _open(tester, door: door);
    expect(find.text('No milestones yet'), findsOneWidget);
    expect(_key('milestone-add'), findsOneWidget);
  });

  testWidgets('while the function is off there is no such part, and nothing is asked', (tester) async {
    final door = await _open(tester, on: false);
    expect(find.text('Milestones'), findsNothing);
    expect(door.callsOf('milestones'), isEmpty);
  });

  testWidgets('the overview says how much is delivered and what comes next', (tester) async {
    await _open(tester, part: 'overview', size: _phone);
    expect(find.text('20% delivered'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(_key('project-delivered')).value, 0.2);
    expect(find.textContaining('Next milestone: First workshop'), findsOneWidget);
  });

  testWidgets('without the function the overview says neither', (tester) async {
    await _open(tester, part: 'overview', on: false);
    expect(find.byKey(const ValueKey('project-figures')), findsOneWidget);
    expect(_key('project-delivered'), findsNothing);
    expect(find.textContaining('Next milestone'), findsNothing);
  });

  testWidgets('new time names a milestone, and under a price whether it is invoiced beside it', (tester) async {
    final door = await _open(tester);
    await _press(tester, 'milestone-menu-$_plan');
    await _press(tester, 'milestone-$_plan-archive');
    await _open(tester, part: 'overview', door: door);
    await _press(tester, 'project-add-time');
    await _press(tester, 'project-field-milestone');
    expect(find.text('Without a milestone'), findsWidgets);
    expect(find.textContaining('Rooms planned'), findsNothing, reason: 'an archived one takes no work');
    await tester.tap(find.text('First workshop').last);
    await settle(tester);
    expect(find.text('Invoice it beside the price'), findsOneWidget);
    await _press(tester, 'project-field-milestone-extra');
    await _type(tester, 'project-field-label', 'Extra chairs');
    await _type(tester, 'project-field-minutes', '1:00');
    await _type(tester, 'project-field-sell', '60');
    await _press(tester, 'project-editor-save');
    final (_, sent) = door.calls.lastWhere((c) => c.$1 == 'add');
    expect((sent['milestone'], sent['extra']), (_workshop, true));
  });

  testWidgets('an entry that stands is put under a milestone, and a refusal keeps the form', (tester) async {
    final door = await _open(tester, part: 'work');
    final choose = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('project-entry-milestone-'),
    );
    await tester.ensureVisible(choose.first);
    await tester.pumpAndSettle();
    await tester.tap(choose.first);
    await settle(tester);
    await _press(tester, 'project-field-milestone');
    await tester.tap(find.text('First workshop').last);
    await settle(tester);
    door.answers['set_milestone'] = const {};
    await _press(tester, 'entry-milestone-save');
    final (_, sent) = door.calls.lastWhere((c) => c.$1 == 'set_milestone');
    expect(sent['milestone'], _workshop);
    expect(_key('entry-milestone-save'), findsNothing);
  });
}
