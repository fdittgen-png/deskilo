// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice "The price includes tax" where the price of an hour or a sale is asked: there for a business that charges VAT on
// a server that keeps it, sent with the price, taken over with the price of an earlier hour, and asked with a price given
// later. The choice of an invoice adds up what is before VAT.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/presentation/project_price_vat.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

Finder _k(String name) => find.byKey(ValueKey(name));

/// Presses the control [name], which is scrolled to first.
Future<void> _press(WidgetTester tester, String name) async {
  await tester.ensureVisible(_k(name).first);
  await tester.pump();
  await tester.tap(_k(name).first);
  await settle(tester);
}

/// Types [text] into the field [name].
Future<void> _type(WidgetTester tester, String name, String text) =>
    tester.enterText(find.descendant(of: _k(name), matching: find.byType(EditableText)), text);

/// Whether the switch [name] is on.
bool _isOn(WidgetTester tester, String name) =>
    tester.widget<SwitchListTile>(find.descendant(of: _k(name), matching: find.byType(SwitchListTile))).value;

/// An hour of [label] at 50, before VAT or with it as [gross] says.
ProjectRow _hour(String id, String label, {bool gross = false}) => {
  ...entry(id, 'Time', label: label, minutes: 60, sell: 50),
  'state': 'ready',
  if (gross) ...{'sell_gross': true, 'sell_net': 4167},
};

/// Opens the work of the project behind [door], or its first page ([head]), on a server at [schema], for a business that charges VAT unless [vat] is off.
Future<void> _work(
  WidgetTester tester,
  FakeProjectDoor door, {
  double width = 1280,
  double scale = 1,
  bool vat = true,
  bool head = false,
  int? schema = projectPriceWithVatSince,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpProjects(
    tester,
    door,
    at: '${Routes.moneyProjects}/p-1',
    size: Size(width, 2400),
    more: [
      businessChargesVatProvider.overrideWithValue(vat),
      currentWorkspaceSchemaProvider.overrideWithValue(schema),
    ],
  );
  if (!head) await openPart(tester, en.projectsTabWork);
}

const _switch = 'project-field-sell-gross';

void main() {
  for (final width in [360.0, 1440.0]) {
    testWidgets('the choice stands under the price at ${width.round()} px with the text doubled, and is sent with it', (tester) async {
      final door = FakeProjectDoor();
      await _work(tester, door, width: width, scale: 2);
      await _press(tester, 'project-add-time');
      expect(find.text(en.projectsFieldSellHourly), findsOneWidget);
      await _type(tester, 'project-field-label', 'Accounts');
      await _type(tester, 'project-field-minutes', '120:00');
      await _type(tester, 'project-field-sell', '50');
      await _press(tester, _switch);
      expect(find.text(en.standaloneInvoiceLineGross), findsOneWidget);
      expect(find.text(en.projectsFieldSellHourlyGross), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _press(tester, 'project-editor-save');
      final filed = door.callsOf('add').single.$2;
      expect((filed['sell'], filed['sell_gross']), ('50', true));
    });
  }

  testWidgets('time that is not billable has no such choice and sends none', (tester) async {
    final door = FakeProjectDoor();
    await _work(tester, door);
    await _press(tester, 'project-add-time');
    await _type(tester, 'project-field-label', 'Accounts');
    await _type(tester, 'project-field-minutes', '2:00');
    await _press(tester, _switch);
    await _press(tester, 'project-field-not-billable');
    expect(_k(_switch), findsNothing);
    await _press(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2.containsKey('sell_gross'), isFalse);
  });

  for (final (name, vat, schema) in [
    ('without VAT', false, projectPriceWithVatSince),
    ('on a server of before', true, projectPriceWithVatSince - 1),
    ('while the server is not known', true, null),
  ]) {
    testWidgets('a business $name is not asked and sends nothing', (tester) async {
      final door = FakeProjectDoor();
      await _work(tester, door, vat: vat, schema: schema);
      await _press(tester, 'project-add-time');
      expect(_k(_switch), findsNothing);
      await _type(tester, 'project-field-label', 'Accounts');
      await _type(tester, 'project-field-minutes', '2:00');
      await _type(tester, 'project-field-sell', '50');
      await _press(tester, 'project-editor-save');
      expect(door.callsOf('add').single.$2.containsKey('sell_gross'), isFalse);
    });
  }

  testWidgets('the next entry takes the choice over with the price, on and off', (tester) async {
    final door = FakeProjectDoor(entries: [_hour('t-1', 'Design', gross: true), _hour('t-2', 'Advice')]);
    // the answer names such a price, so the server keeps it whatever its number
    await _work(tester, door, schema: null);
    await _press(tester, 'project-add-time');
    await _press(tester, 'project-rate-t-1');
    expect(_isOn(tester, _switch), isTrue);
    await _press(tester, 'project-rate-t-2');
    expect(_isOn(tester, _switch), isFalse);
  });

  testWidgets('the choice of an invoice adds up what is before VAT', (tester) async {
    await _work(tester, FakeProjectDoor(entries: [_hour('t-1', 'Design', gross: true), _hour('t-2', 'Advice')]), head: true);
    await _press(tester, 'project-invoice');
    // the day of the work is still to come, so nothing is ticked at first
    await _press(tester, 'project-choice-all');
    expect(find.text('€41.67'), findsOneWidget);
    expect(find.text('€91.67'), findsOneWidget);
    expect(find.textContaining('€50.00 ${en.standaloneInvoiceLineGrossMark}'), findsWidgets);
  });

  testWidgets('a price given later brings its choice', (tester) async {
    final door = FakeProjectDoor(
      entries: [
        {...entry('t-1', 'Time', label: 'Accounts', minutes: 60, sell: null), 'state': 'not_billable'},
      ],
    );
    await _work(tester, door);
    await _press(tester, 'project-entry-billable-t-1');
    await _type(tester, 'project-price-field', '60');
    expect(find.byType(ProjectPriceVatSwitch), findsOneWidget);
    await _press(tester, 'project-price-gross');
    await _press(tester, 'project-price-save');
    final sent = door.callsOf('set_billable').single.$2;
    expect((sent['sell'], sent['sell_gross']), ('60', true));
  });
}
