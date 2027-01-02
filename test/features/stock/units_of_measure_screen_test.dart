// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- Settings > Units of measure as a person uses it, at a phone and a desk width: the units are listed by what they
// measure with their conversion line (1 km = 1000 m); a new unit is made from a code, a name, what it measures and its factor
// (the fields name their own problem); a built-in takes a word of the business's own but not another factor; an unused unit is
// archived and shown again, a used one is refused in words; a failed read says so and reads again.
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/demo_workspace_units.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/kit/records_table_cells.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/units_of_measure_screen.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

final _en = AppLocalizationsEn();

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<DemoWorkspaceUnits> _open(
  WidgetTester tester,
  Size size, {
  WorkspaceUnits Function(WorkspaceUnits)? wrap,
  Future<void> Function(DemoWorkspaceUnits)? seed,
  bool on = true,
  bool owner = true,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'unitsOfMeasure': on});
  if (!owner) workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
  final conversions = DemoUnitConversions();
  final units = DemoWorkspaceUnits()..onSaved = conversions.unitSaved;
  conversions.unitsOf = units.heldBy;
  await seed?.call(units);
  await pumpApp(
    tester,
    const UnitsOfMeasureScreen(),
    size: size,
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      workspaceUnitsProvider.overrideWithValue(wrap == null ? units : wrap(units)),
      unitConversionsProvider.overrideWithValue(conversions),
    ],
  );
  await _frames(tester);
  return units;
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pump();
}

/// #4795 -- the unit [code]'s row at the desk, its card on a phone.
Finder _unit(String code) => find.byWidgetPredicate(
  (w) => w.key == ValueKey('records-row-$code') || w.key == ValueKey('measure-unit-$code'),
);

/// Brings the unit [code] into the table: its code typed in the table's filter.
Future<void> _show(WidgetTester tester, String code) async {
  await tester.enterText(find.descendant(of: find.byType(RecordsFilterField), matching: find.byType(EditableText)), code);
  await _frames(tester);
  await tester.ensureVisible(_unit(code).first);
  await tester.pump();
}

/// Picks "Length" in the dimension field of the open sheet.
Future<void> _pickLength(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('measure-unit-dimension')));
  await _frames(tester);
  await tester.tap(find.text(_en.measureDimensionLength).last);
  await _frames(tester);
}

Future<void> _drum(DemoWorkspaceUnits units) =>
    units.save('ws-1', requestId: 'seed', draft: const MeasureUnitDraft(code: 'drum', label: 'Cable drum', dimension: UnitDimension.length, factorNum: 50));

class _Flaky implements WorkspaceUnits {
  _Flaky(this._inner);

  final WorkspaceUnits _inner;
  int reads = 0;

  @override
  Future<List<WorkspaceUnit>> units(String workspaceId) => ++reads == 1 ? Future.error(Exception('down')) : _inner.units(workspaceId);

  @override
  Future<WorkspaceUnit> save(String workspaceId, {required String requestId, required MeasureUnitDraft draft}) =>
      _inner.save(workspaceId, requestId: requestId, draft: draft);

  @override
  Future<void> archive(String workspaceId, {required String requestId, required String code, required bool archived}) =>
      _inner.archive(workspaceId, requestId: requestId, code: code, archived: archived);
}

/// Nothing on the page makes, changes or archives a unit or a conversion.
void _expectOnlyRead() {
  for (final key in ['measure-units-new', 'unit-conversion-new', 'measure-unit-archive-drum']) {
    expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
  }
  expect(find.byTooltip(_en.unitConversionDelete), findsNothing);
}

void main() {
  for (final (name, size) in [('a phone', const Size(390, 844)), ('a desk', const Size(1440, 900))]) {
    group('on $name', () {
      testWidgets('while the function is off the owner reads the units and is offered the switch', (tester) async {
        await _open(tester, size, seed: _drum, on: false);
        expect(find.textContaining('${_en.featureUnitsOfMeasureTitle} is switched off in'), findsOneWidget);
        expect(find.text(_en.closedPageSwitchOn), findsOneWidget);
        expect(find.textContaining('1 km = 1000 m. The built-in units are always there.'), findsOneWidget);
        expect(find.textContaining('add your own'), findsNothing, reason: 'nobody can add one while it is off');
        _expectOnlyRead();
        await _show(tester, 'drum');
        expect(_unit('drum'), findsWidgets, reason: 'what the business has stays readable');
        await tester.tap(_unit('drum').first, warnIfMissed: false);
        await _frames(tester);
        expect(find.byKey(const ValueKey('measure-unit-name')), findsNothing, reason: 'a row opens nothing to change');
        expect(find.text(_en.measureUnitArchive), findsNothing);
      });

      testWidgets('while the function is off a helper is told to ask the owner', (tester) async {
        await _open(tester, size, seed: _drum, on: false, owner: false);
        expect(find.textContaining('Ask the owner'), findsOneWidget);
        expect(find.text(_en.closedPageSwitchOn), findsNothing);
        _expectOnlyRead();
      });

      testWidgets('the units are listed by what they measure, each with its conversion line', (tester) async {
        await _open(tester, size);
        // #4795 -- what each unit measures, in its row (brought into the table by its code)
        await _show(tester, 'kg');
        expect(find.textContaining(_en.measureDimensionMass), findsWidgets);
        await _show(tester, 'km');
        expect(find.textContaining(_en.measureDimensionLength), findsWidgets);
        expect(find.descendant(of: _unit('km'), matching: find.textContaining('1 km = 1,000 m')), findsOneWidget);
        expect(find.descendant(of: _unit('km'), matching: find.textContaining(_en.measureUnitBuiltIn)), findsOneWidget);
        // #5061 -- the base unit of what it measures does not restate itself ("1 m2 = 1 m²")
        await _show(tester, 'm2');
        expect(find.descendant(of: _unit('m2'), matching: find.textContaining('=')), findsNothing);
        expect(find.descendant(of: _unit('m2'), matching: find.textContaining(_en.measureUnitBuiltIn)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a new unit is made from a code, a name, a dimension and a factor', (tester) async {
        final units = await _open(tester, size);
        await tester.tap(find.byKey(const ValueKey('measure-units-new')));
        await _frames(tester);
        await _enter(tester, 'measure-unit-code', 'drum');
        await _enter(tester, 'measure-unit-name', 'Cable drum');
        await _pickLength(tester);
        await _enter(tester, 'measure-unit-factor', '50');
        await tester.tap(find.byKey(const ValueKey('measure-unit-save')));
        await _frames(tester);
        final drum = (await units.units('ws-1')).firstWhere((u) => u.code == 'drum');
        expect([drum.label, drum.dimension, drum.factorNum, drum.factorDen], ['Cable drum', UnitDimension.length, 50, 1]);
        await _show(tester, 'drum');
        expect(find.descendant(of: _unit('drum'), matching: find.textContaining('1 drum = 50 m')), findsOneWidget);
      });

      testWidgets('an empty form names each of its problems and saves nothing', (tester) async {
        final units = await _open(tester, size);
        final held = (await units.units('ws-1')).length;
        await tester.tap(find.byKey(const ValueKey('measure-units-new')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('measure-unit-save')));
        await _frames(tester);
        expect(find.text(_en.measureReasonName), findsOneWidget);
        expect(find.text(_en.measureReasonDimension), findsOneWidget);
        expect(find.text(_en.measureReasonFactorMissing), findsOneWidget, reason: 'nothing was typed');
        expect(find.text(_en.stockReasonOutOfRange), findsNothing);
        expect((await units.units('ws-1')).length, held, reason: 'nothing was saved');
      });

      testWidgets('a built-in takes the business\'s own word, and its factor cannot be typed', (tester) async {
        final units = await _open(tester, size);
        await _show(tester, 'km');
        await tester.tap(_unit('km'));
        await _frames(tester);
        expect(tester.widget<AppTextField>(find.byKey(const ValueKey('measure-unit-factor'))).enabled, isFalse);
        await _enter(tester, 'measure-unit-name', 'Kilometre');
        await tester.tap(find.byKey(const ValueKey('measure-unit-save')));
        await _frames(tester);
        expect((await units.units('ws-1')).firstWhere((u) => u.code == 'km').label, 'Kilometre');
        expect(find.text('Kilometre'), findsOneWidget);
      });

      testWidgets('an unused unit is archived and shown again', (tester) async {
        final units = await _open(tester, size, seed: _drum);
        await _show(tester, 'drum');
        await tapRowAction(tester, 'measure-unit', 'archive', 'drum');
        expect((await units.units('ws-1')).firstWhere((u) => u.code == 'drum').archived, isTrue);
        expect(find.descendant(of: _unit('drum'), matching: find.textContaining(_en.measureUnitArchivedTag)), findsOneWidget);
        await tapRowAction(tester, 'measure-unit', 'archive', 'drum');
        expect((await units.units('ws-1')).firstWhere((u) => u.code == 'drum').archived, isFalse);
      });

      testWidgets('a unit in use cannot be archived, and the refusal is told in words', (tester) async {
        final units = await _open(tester, size, seed: (u) async {
          await _drum(u);
          u.usedBy = (workspaceId, code) => code == 'drum';
        });
        await _show(tester, 'drum');
        await tapRowAction(tester, 'measure-unit', 'archive', 'drum');
        expect(find.text(_en.measureReasonArchiveInUse), findsOneWidget);
        expect((await units.units('ws-1')).firstWhere((u) => u.code == 'drum').archived, isFalse);
      });

      testWidgets('a failed read says so, and reads again', (tester) async {
        await _open(tester, size, wrap: _Flaky.new);
        expect(find.byKey(const ValueKey('records-failed')), findsOneWidget); // #4795 -- the records table says it
        await tester.tap(find.byKey(const ValueKey('records-retry')));
        await _frames(tester);
        expect(find.byKey(const ValueKey('records-failed')), findsNothing);
        await _show(tester, 'km'); // the units are read again
      });
    });
  }
}
