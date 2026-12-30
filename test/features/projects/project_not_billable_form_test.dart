// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Hours nobody is billed for, on the page of a project: written down without a price, shown without an amount, and given a
// price later when somebody is billed for them after all.
import 'package:deskilo/core/demo/data/demo_project_team.dart' show demoProjectRefused;
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/presentation/project_invoice_lines.dart' show ProjectChoiceLine;
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// Presses [name] and lets the page answer.
Future<void> _press(WidgetTester tester, String name) async {
  await tester.ensureVisible(_k(name));
  await tester.tap(_k(name));
  await settle(tester);
}

/// Types [text] into the field [name].
Future<void> _type(WidgetTester tester, String name, String text) =>
    tester.enterText(find.descendant(of: _k(name), matching: find.byType(EditableText)), text);

/// The text the field [name] shows.
String _text(WidgetTester tester, String name) =>
    tester.widget<EditableText>(find.descendant(of: _k(name), matching: find.byType(EditableText))).controller.text;

/// Two hours of work on the project, sold at [sell] an hour, as far as [state].
ProjectRow _time(String id, {num? sell, String state = 'not_billable'}) => {
  ...entry(id, 'Time', label: 'Accounts', minutes: 120, sell: sell),
  'state': state,
};

/// Opens the work of the project behind [door], in a window [width] wide with the text at [scale].
Future<void> _work(WidgetTester tester, FakeProjectDoor door, {double width = 1280, double scale = 1}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: Size(width, 2400));
  await openPart(tester, en.projectsTabWork);
}

/// Opens the form of new time and says what was done and for how long.
Future<void> _newTime(WidgetTester tester) async {
  await _press(tester, 'project-add-time');
  await _type(tester, 'project-field-label', 'Accounts');
  await _type(tester, 'project-field-minutes', '2:00');
}

void main() {
  testWidgets('time is billable at first and needs its price', (tester) async {
    final door = FakeProjectDoor();
    await _work(tester, door);
    await _newTime(tester);
    expect(tester.widget<SwitchListTile>(find.descendant(of: _k('project-field-not-billable'), matching: find.byType(SwitchListTile))).value, isFalse);
    await _press(tester, 'project-editor-save');
    expect(find.text(en.projectsRequired), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);
    await _type(tester, 'project-field-sell', '0');
    await _press(tester, 'project-editor-save');
    expect(find.text(en.projectsAmount(2)), findsOneWidget);
    await _type(tester, 'project-field-sell', '80');
    await _press(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['sell'], filed.containsKey('billable')), ('80', false));
  });

  testWidgets('not billable it asks for no price and sends none; turned off again what was typed is back', (tester) async {
    final door = FakeProjectDoor();
    await _work(tester, door);
    await _newTime(tester);
    await _type(tester, 'project-field-sell', '80');
    await _type(tester, 'project-field-cost', '40');
    await _press(tester, 'project-field-not-billable');
    expect(_k('project-field-sell'), findsNothing);
    expect(_text(tester, 'project-field-cost'), '40', reason: 'the cost stays');
    await _press(tester, 'project-field-not-billable');
    expect(_text(tester, 'project-field-sell'), '80');
    await _press(tester, 'project-field-not-billable');
    await _type(tester, 'project-field-cost', '');
    await _press(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['label'], filed['minutes'], filed['sell'], filed['billable']), ('Accounts', 120, null, false));
    expect(_k('project-editor-save'), findsNothing);
  });

  testWidgets('a refusal keeps the choice and what was typed, and a sale has no such choice', (tester) async {
    final door = FakeProjectDoor()..failures['add'] = demoProjectRefused('minutes', 'too_large');
    await _work(tester, door);
    await _newTime(tester);
    await _press(tester, 'project-field-not-billable');
    await _press(tester, 'project-editor-save');
    expect(find.text(en.projectsTimeUnread), findsOneWidget);
    expect(_k('project-field-sell'), findsNothing);
    expect(_text(tester, 'project-field-label'), 'Accounts');
    Navigator.of(tester.element(_k('project-editor-save'))).pop(false);
    await settle(tester);
    await _press(tester, 'project-add-sale');
    expect(_k('project-field-not-billable'), findsNothing);
  });

  testWidgets('an event becomes time nobody is billed for', (tester) async {
    final door = FakeProjectDoor(entries: [entry('e-1', 'Event', label: 'Kickoff', minutes: 30, sell: null)]);
    await _work(tester, door);
    await _press(tester, 'project-entry-log-e-1');
    await _press(tester, 'project-field-not-billable');
    await _press(tester, 'project-editor-save');
    final filed = door.callsOf('convert').single.$2;
    expect((filed['id'], filed['sell'], filed['billable']), ('e-1', null, false));
  });

  testWidgets('the card says that it is not billable and shows no amount', (tester) async {
    await _work(tester, FakeProjectDoor(entries: [_time('t-1')]));
    final card = _k('project-entry-t-1');
    expect(find.descendant(of: _k('project-entry-state-t-1'), matching: find.text(en.projectsNotBillable)), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('0.00')), findsNothing);
    expect(find.descendant(of: card, matching: find.textContaining('€')), findsNothing);
  });

  testWidgets('to be billed it needs a price, by the rules of an amount; two presses save it once', (tester) async {
    final door = FakeProjectDoor(entries: [_time('t-1')]);
    await _work(tester, door);
    await _press(tester, 'project-entry-billable-t-1');
    expect(door.callsOf('set_billable'), isEmpty, reason: 'the price is asked first');
    expect(find.text(en.projectsMakeBillable), findsOneWidget);
    for (final (typed, said) in [('', en.projectsRequired), ('0', en.projectsAmount(2))]) {
      await _type(tester, 'project-price-field', typed);
      await _press(tester, 'project-price-save');
      expect(find.text(said), findsOneWidget);
    }
    expect(door.callsOf('set_billable'), isEmpty);
    await _type(tester, 'project-price-field', '65,5');
    final reads = door.callsOf('entries').length;
    await tester.tap(_k('project-price-save'));
    await tester.tap(_k('project-price-save'), warnIfMissed: false);
    await settle(tester);
    expect(door.callsOf('set_billable').single.$2, {'id': 't-1', 'project': 'p-1', 'billable': true, 'sell': '65.5'});
    expect(_k('project-price-field'), findsNothing);
    expect(door.callsOf('entries').length, greaterThan(reads), reason: 'the work is read again');
  });

  testWidgets('a refusal of the server stands at the price, and what was typed stays', (tester) async {
    final door = FakeProjectDoor(entries: [_time('t-1')]);
    await _work(tester, door);
    await _press(tester, 'project-entry-billable-t-1');
    await _type(tester, 'project-price-field', '65');
    for (final (reason, said) in [('too_large', en.projectsTooLarge), ('unexpected', en.projectsPricedMeanwhile)]) {
      door.failures['set_billable'] = demoProjectRefused('sell', reason);
      await _press(tester, 'project-price-save');
      expect(find.descendant(of: _k('project-price-field'), matching: find.text(said)), findsOneWidget);
      expect(_text(tester, 'project-price-field'), '65');
    }
    door.failures['set_billable'] = demoProjectRefused('project', 'closed');
    await _press(tester, 'project-price-save');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    door.failures.clear();
    await _press(tester, 'project-price-save');
    expect(_k('project-price-field'), findsNothing);
  });

  testWidgets('time that has a price is billed again without a question', (tester) async {
    final door = FakeProjectDoor(entries: [_time('t-1', sell: 80)]);
    await _work(tester, door);
    await _press(tester, 'project-entry-billable-t-1');
    expect(door.callsOf('set_billable').single.$2, {'id': 't-1', 'project': 'p-1', 'billable': true});
  });

  testWidgets('chosen for an invoice it is asked for its price there, and is ticked then', (tester) async {
    final door = FakeProjectDoor(entries: [_time('a', sell: 80, state: 'ready'), _time('b')]);
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: const Size(1280, 2400));
    await _press(tester, 'project-invoice');
    expect(_k('project-choice-b'), findsNothing, reason: 'no invoice offers it');
    await _press(tester, 'project-held-billable-b');
    await _type(tester, 'project-price-field', '50');
    door.entries[1] = _time('b', sell: 50, state: 'ready');
    await _press(tester, 'project-price-save');
    expect(door.callsOf('set_billable').single.$2['sell'], '50');
    expect(_k('project-choice-b'), findsOneWidget);
  });

  testWidgets('a line without a price has none on the invoice form either', (tester) async {
    final door = FakeProjectDoor(entries: [_time('a', state: 'ready')]);
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: const Size(1280, 2400));
    await _press(tester, 'project-invoice');
    final line = find.ancestor(of: _k('project-choice-a'), matching: find.byType(ProjectChoiceLine));
    expect(line, findsOneWidget);
    expect(find.descendant(of: line, matching: find.textContaining('0.00')), findsNothing);
  });

  testWidgets('in the Demo hours are written down without a price, and billed once they get one', (tester) async {
    final door = LossyDoor();
    await door.server(ws, 'create', project()..remove('category_id'));
    await _work(tester, door);
    await _newTime(tester);
    await _press(tester, 'project-field-not-billable');
    await _press(tester, 'project-editor-save');
    Future<(Object?, Object?)> stands() async {
      final row = (await door.held('entries')).singleWhere((e) => e['label'] == 'Accounts');
      return (row['state'], row['sell']);
    }

    expect(await stands(), ('not_billable', null));
    final id = (await door.held('entries')).single['id'];
    await _press(tester, 'project-entry-billable-$id');
    await _type(tester, 'project-price-field', '65');
    await _press(tester, 'project-price-save');
    expect(await stands(), ('ready', 65));
    expect(_k('project-entry-billable-$id'), findsNothing);
    expect(find.descendant(of: _k('project-entry-$id'), matching: find.textContaining('€130.00')), findsOneWidget);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('the form, the card and the price fit ${width.toInt()} px in large text', (tester) async {
      await _work(tester, FakeProjectDoor(entries: [_time('t-1')]), width: width, scale: 2);
      expect(_k('project-entry-state-t-1'), findsOneWidget);
      await _press(tester, 'project-entry-billable-t-1');
      expect(_k('project-price-field'), findsOneWidget);
      Navigator.of(tester.element(_k('project-price-field'))).pop(false);
      await settle(tester);
      await _press(tester, 'project-add-time');
      await _press(tester, 'project-field-not-billable');
      expect(_k('project-field-sell'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
