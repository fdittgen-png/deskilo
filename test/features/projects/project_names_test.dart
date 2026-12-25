// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer who was archived and a supplier who was switched off stay named wherever a project or an entry holds them,
// and are offered for nothing new. Planned hours of 0 are said in words about hours.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

const _archived = BillingParty(
  subjectId: 'c-9',
  revision: 1,
  capacity: 'business',
  archived: true,
  draft: BillingPartyDraft(company: 'Maison Basse', countryCode: 'FR'),
);

const _switchedOff = Supplier(id: 's-9', number: '9', name: 'Studio Sud', status: SupplierStatus.archived);

/// The projects of [door], for a business that archived one of its two customers and switched off one of its two
/// suppliers.
Future<void> _pump(WidgetTester tester, FakeProjectDoor door, {String at = Routes.moneyProjects, Size size = _phone}) =>
    pumpProjects(
      tester,
      door,
      at: at,
      size: size,
      customers: const [customer, _archived],
      suppliers: () async => const [supplier, _switchedOff],
    );

/// The door of one project for the archived customer, with a time the switched-off supplier worked.
FakeProjectDoor _door() => FakeProjectDoor(
  projects: [
    {...project(), 'customer': 'c-9', 'revision': 3},
  ],
  entries: [entry('t-1', 'Time', supplier: 's-9')],
);

/// Taps the control under [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final it = find.byKey(ValueKey(key));
  await tester.ensureVisible(it);
  await settle(tester);
  await tester.tap(it);
  await settle(tester);
}

Finder _field(String key) => find.byKey(ValueKey('project-field-$key'));

/// Types [text] in the field [key].
Future<void> _type(WidgetTester tester, String key, String text) =>
    tester.enterText(find.descendant(of: _field(key), matching: find.byType(TextField)), text);

void main() {
  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    testWidgets('on a $name, an archived customer and a switched-off supplier are named', (tester) async {
      final door = _door();
      await _pump(tester, door, size: size);
      expect(find.textContaining('Maison Basse'), findsWidgets, reason: 'in the list');

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, door, size: size, at: '${Routes.moneyProjects}/p-1');
      expect(find.textContaining('Maison Basse'), findsWidgets, reason: 'on the page');
      expect(find.textContaining('(Studio Sud)'), findsOneWidget, reason: 'on the entry');
    });
  }

  testWidgets('neither is offered for a new project or a new time', (tester) async {
    await _pump(tester, FakeProjectDoor());
    await _tap(tester, 'projects-new');
    await _tap(tester, 'project-field-customer');
    expect(find.text('Atelier Lumi').last, findsOneWidget);
    expect(find.text('Maison Basse'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, FakeProjectDoor(), at: '${Routes.moneyProjects}/p-1');
    await _tap(tester, 'project-add-time');
    await _tap(tester, 'project-field-supplier');
    expect(find.text('Studio Nord'), findsWidgets);
    expect(find.text('Studio Sud'), findsNothing);
  });

  testWidgets('a project keeps the customer it holds: the form shows them and saves another change', (tester) async {
    final door = _door();
    await _pump(tester, door, at: '${Routes.moneyProjects}/p-1');
    await _tap(tester, 'project-edit');
    expect(find.descendant(of: _field('customer'), matching: find.text('Maison Basse')), findsWidgets);
    await _type(tester, 'label', 'Website relaunch');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('update').single.$2;
    expect((filed['title'], filed['customer']), ('Website relaunch', 'c-9'));
  });

  testWidgets('planned hours of 0 are said in words about hours, by the form and after a refusal', (tester) async {
    const words = 'Enter more than 0 hours, or leave it empty.';
    final door = FakeProjectDoor(
      projects: [
        {...project(), 'revision': 3},
      ],
    );
    await _pump(tester, door, at: '${Routes.moneyProjects}/p-1');
    await _tap(tester, 'project-edit');
    for (final typed in ['0', '0,00']) {
      await _type(tester, 'hours', typed);
      await _tap(tester, 'project-editor-save');
      expect(
        find.descendant(of: _field('hours'), matching: find.text(words)),
        findsOneWidget,
        reason: typed,
      );
    }
    expect(door.callsOf('update'), isEmpty);

    door.failures['update'] = Refusal(
      code: DkCode.dkg11,
      message: 'refused',
      details: jsonEncode({'field': 'hours', 'reason': 'not_positive'}),
    );
    await _type(tester, 'hours', '5');
    await _tap(tester, 'project-editor-save');
    expect(find.descendant(of: _field('hours'), matching: find.text(words)), findsOneWidget);

    // more decimals than hours are kept with is another matter
    await _type(tester, 'hours', '1.234');
    await _tap(tester, 'project-editor-save');
    expect(find.descendant(of: _field('hours'), matching: find.text(en.projectsAmount(2))), findsOneWidget);
  });
}
