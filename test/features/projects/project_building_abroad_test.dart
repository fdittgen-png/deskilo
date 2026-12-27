// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the building of a project stands and who owes the VAT there: asked for work on a building only, cleared with the
// kind of service, and never asked by a server that does not keep it.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _countryField = ValueKey('project-place-country');
const _owes = ValueKey('project-place-owes');

/// A project on a building, as a server that keeps the place answers it.
ProjectRow _onBuilding({Map<String, Object?> holds = const {}}) => {
  ...project(),
  'lead': null,
  'supply': 'property',
  'vat_rate_id': null,
  'cost_budget': null,
  'revision': 3,
  'place_country': null,
  'place_vat_reviewed': null,
  ...holds,
};

/// The Demo's book as a door: what is saved is there when it is read again.
class _BookDoor extends FakeProjectDoor {
  _BookDoor() : super(projects: [], entries: []);

  final _server = demoProjects(
    () => throw StateError('no sales in this test'),
    () => throw StateError('no purchases in this test'),
  );

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) {
    calls.add((op, data));
    return _server(w, op, data);
  }
}

/// The projects over [door], for a business that charges VAT.
Future<void> _pump(WidgetTester tester, FakeProjectDoor door, {Size size = const Size(1440, 1600)}) => pumpProjects(
  tester,
  door,
  size: size,
  features: const {WorkspaceFeature.standaloneInvoicing},
  more: [
    vatRatesProvider.overrideWith((ref) async => const []),
    businessChargesVatProvider.overrideWithValue(true),
  ],
);

/// Taps [it], brought into view first.
Future<void> _tap(WidgetTester tester, Finder it) async {
  await tester.ensureVisible(it);
  await settle(tester);
  await tester.tap(it);
  await settle(tester);
}

/// Picks the kind of service that reads [text].
Future<void> _supply(WidgetTester tester, String text) async {
  await _tap(tester, find.byKey(const ValueKey('project-field-supply')));
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// Types [code] as the country of the building and leaves the field.
Future<void> _country(WidgetTester tester, String code) async {
  await tester.ensureVisible(find.byKey(_countryField));
  await tester.enterText(find.byKey(_countryField), code);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
}

/// The form of the first project of the list.
Future<void> _edit(WidgetTester tester) async {
  await tester.tap(find.text('Website').first);
  await settle(tester);
  await _tap(tester, find.byKey(const ValueKey('project-edit')));
}

Future<void> _save(WidgetTester tester) => _tap(tester, find.byKey(const ValueKey('project-editor-save')));

bool _isOn(WidgetTester tester) => tester.widget<SwitchListTile>(find.byKey(_owes)).value;

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('on a $name, a building abroad is chosen, judged, saved and read again', (tester) async {
      final door = _BookDoor();
      await _pump(tester, door, size: size);
      await _tap(tester, find.byKey(const ValueKey('projects-new')));
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('project-field-label')), matching: find.byType(TextField)),
        'Website',
      );
      await _tap(tester, find.byKey(const ValueKey('project-field-customer')));
      await tester.tap(find.text('Atelier Lumi').last);
      await settle(tester);
      await _tap(tester, find.byKey(const ValueKey('project-more')));
      expect(find.byKey(_countryField), findsNothing);
      await _supply(tester, en.projectsSupplyProperty);
      expect(find.byKey(_countryField), findsOneWidget);
      expect(find.text(en.buildingPlaceCountry), findsOneWidget);
      expect(find.byKey(_owes), findsNothing);
      await _country(tester, 'AT');
      expect(_isOn(tester), isFalse);
      expect(find.text(en.buildingPlaceOwesWhy), findsOneWidget);
      await _tap(tester, find.byKey(_owes));
      await _save(tester);
      expect(door.callsOf('create').single.$2, containsPair('place_country', 'AT'));
      expect(door.callsOf('create').single.$2, containsPair('place_vat_reviewed', true));
      await _edit(tester);
      expect(_isOn(tester), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('another country clears the switch, and both are sent', (tester) async {
    final door = FakeProjectDoor(projects: [_onBuilding(holds: {'place_country': 'DE', 'place_vat_reviewed': true})]);
    await _pump(tester, door);
    await _edit(tester);
    await _country(tester, 'AT');
    expect(_isOn(tester), isFalse);
    await _save(tester);
    expect(door.callsOf('update').single.$2, containsPair('place_country', 'AT'));
    expect(door.callsOf('update').single.$2, containsPair('place_vat_reviewed', false));
  });

  testWidgets('another customer clears the switch, in sight and as sent', (tester) async {
    final door = FakeProjectDoor(projects: [_onBuilding(holds: {'customer': null, 'place_country': 'AT', 'place_vat_reviewed': true})]);
    await _pump(tester, door);
    await _edit(tester);
    expect(_isOn(tester), isTrue);
    await _tap(tester, find.byKey(const ValueKey('project-field-customer')));
    await tester.tap(find.text('Atelier Lumi').last);
    await settle(tester);
    expect(_isOn(tester), isFalse);
    await _save(tester);
    expect(door.callsOf('update').single.$2, containsPair('place_vat_reviewed', false));
  });

  testWidgets('another kind of service and back again asks anew', (tester) async {
    await _pump(tester, FakeProjectDoor(projects: [_onBuilding(holds: {'place_country': 'AT', 'place_vat_reviewed': true})]));
    await _edit(tester);
    await _supply(tester, en.projectsSupplyGeneral);
    await _supply(tester, en.projectsSupplyProperty);
    expect(_isOn(tester), isFalse);
  });

  testWidgets('with another kind of service both are gone and sent as none', (tester) async {
    final door = FakeProjectDoor(projects: [_onBuilding(holds: {'place_country': 'DE', 'place_vat_reviewed': true})]);
    await _pump(tester, door);
    await _edit(tester);
    await _supply(tester, en.projectsSupplyGeneral);
    expect(find.byKey(_countryField), findsNothing);
    expect(find.byKey(_owes), findsNothing);
    await _save(tester);
    expect(door.callsOf('update').single.$2, containsPair('place_country', null));
    expect(door.callsOf('update').single.$2, containsPair('place_vat_reviewed', null));
  });

  testWidgets('a server that keeps no place is asked nothing and sent nothing', (tester) async {
    final old = _onBuilding()
      ..remove('place_country')
      ..remove('place_vat_reviewed');
    final door = FakeProjectDoor(projects: [old]);
    await _pump(tester, door);
    await _edit(tester);
    expect(find.byKey(const ValueKey('project-field-supply')), findsOneWidget);
    expect(find.byKey(_countryField), findsNothing);
    await _save(tester);
    for (final sent in door.callsOf('update')) {
      expect(sent.$2.keys, isNot(contains('place_country')));
    }
  });

  for (final (reason, supply, field, words) in [
    ('unknown', 'property', 'place-country', en.buildingPlaceUnknown),
    ('unexpected', 'general', 'supply', en.buildingPlaceNotExpected),
  ]) {
    testWidgets('a country refused as $reason is said at the $field', (tester) async {
      final door = FakeProjectDoor(projects: [_onBuilding(holds: {'supply': supply, 'cost_budget': 500})])
        ..failures['update'] = Refusal(
          code: DkCode.dkg11,
          message: 'refused',
          details: jsonEncode({'field': 'place_country', 'reason': reason}),
        );
      await _pump(tester, door);
      await _edit(tester);
      await _save(tester);
      expect(find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.text(words)), findsOneWidget);
      expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
    });
  }
}
