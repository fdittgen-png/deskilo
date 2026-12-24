// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- a free line of a quote or an invoice may be sold in a unit of the business's own (kilometres, a drum of cable): the
// picker is one list, the business's units and the times and the flat rate of the app, and the line carries its code and its
// UN/ECE code. A line stored in a unit that is no longer offered keeps it, as it was saved.
import 'package:deskilo/core/format/decimal_input.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _drum = LineUnit(code: 'drum', label: 'Drum', unEceCode: 'DR');
const _km = LineUnit(code: 'km', unEceCode: 'KMT');
const _piece = LineUnit(code: 'piece', unEceCode: 'C62');

Future<BuildContext> _pump(WidgetTester tester, StandaloneLineForm form, List<LineUnit> units) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  // the picker reads the business's units through a provider (#4545): by default none, so the editor's own are offered
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, setState) {
                context = c;
                return StandaloneLineEditor(index: 0, form: form, rates: const [], units: units, onChanged: () => setState(() {}), onRemove: null);
              },
            ),
          ),
        ),
      ),
    ),
  );
  return context;
}

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('standalone-line-0-unit')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a unit of the business is offered and the line carries its code and its UN/ECE code', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    final context = await _pump(tester, form, [_piece, _km, _drum]);
    await _pick(tester, 'Drum');
    final unit = form.toLine(context).toWire()['unit']! as Map;
    expect(unit['code'], 'drum');
    expect(unit['label'], 'Drum');
    expect(unit['un_ece_code'], 'DR');
  });

  testWidgets('a built-in the business has is offered under the app\'s own word, with its UN/ECE code', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    final context = await _pump(tester, form, [_piece, _km]);
    await tester.tap(find.byKey(const ValueKey('standalone-line-0-unit')));
    await tester.pumpAndSettle();
    expect(form.units.where((u) => u.code == 'piece'), hasLength(1), reason: 'the piece is not listed twice');
    await tester.tap(find.text('km').last);
    await tester.pumpAndSettle();
    final unit = form.toLine(context).toWire()['unit']! as Map;
    expect(unit['code'], 'km');
    expect(unit['un_ece_code'], 'KMT');
  });

  testWidgets('the app adds the times and the flat rate with their UN/ECE codes, and one hour only', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    await _pump(tester, form, const [_piece, LineUnit(code: 'h', unEceCode: 'HUR'), _km]);
    expect(
      {for (final u in form.units) u.code: u.unEceCode},
      {'piece': 'C62', 'h': 'HUR', 'km': 'KMT', 'day': 'DAY', 'week': 'WEE', 'month': 'MON', 'year': 'ANN', 'flat': 'LS'},
    );
    await tester.tap(find.byKey(const ValueKey('standalone-line-0-unit')));
    await tester.pumpAndSettle();
    for (final word in ['hour', 'day', 'week', 'month', 'year', 'flat rate']) {
      expect(find.text(word), findsOneWidget, reason: word);
    }
    expect(find.text('h'), findsNothing);
  });

  testWidgets('a unit the business has for a week stands for the app\'s', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    await _pump(tester, form, const [_piece, LineUnit(code: 'wk', label: 'Working week', unEceCode: 'WEE')]);
    expect([for (final u in form.units) if (u.unEceCode == 'WEE') u.code], ['wk']);
  });

  testWidgets('a new line starts as a piece', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    final context = await _pump(tester, form, const [_piece]);
    expect(form.toLine(context).toWire()['unit'], {'code': 'piece', 'label': 'piece', 'un_ece_code': 'C62'});
  });

  for (final (code, label, un) in [('hour', 'heure', 'HUR'), ('day', 'jour', 'DAY'), ('job', 'forfait', 'LS'), ('drum', 'Drum', 'DR')]) {
    testWidgets('a line saved in "$code" opens and is saved as it was', (tester) async {
      final saved = StandaloneLine(
        description: 'Work',
        quantity: '3',
        unitCode: code,
        unitLabel: label,
        unEceCode: un,
        unitPrice: '80',
        vatRateId: 'rate-1',
        lineId: 'line-1',
      );
      final form = StandaloneLineForm(from: saved);
      addTearDown(form.dispose);
      final context = await _pump(tester, form, const [_piece, LineUnit(code: 'h', unEceCode: 'HUR')]);
      expect(tester.takeException(), isNull);
      expect(form.toLine(context).toWire(), saved.toWire());
      if (code == 'hour') expect(form.units.where((u) => u.code == 'h'), isEmpty, reason: 'one hour, the line\'s own');
    });
  }

  testWidgets('a quantity shows no empty decimals', (tester) async {
    final form = StandaloneLineForm(
      from: const StandaloneLine(description: 'Work', quantity: '16.000000', unitCode: 'hour', unitLabel: 'h', unEceCode: 'HUR', unitPrice: '80'),
    );
    addTearDown(form.dispose);
    final context = await _pump(tester, form, const []);
    expect(form.quantityField.text, '16');
    expect(form.toLine(context).quantity, '16');
    expect(withoutEmptyDecimals('2.50'), '2.5');
    expect(withoutEmptyDecimals('100'), '100');
  });

  testWidgets('a unit the business does not have is not offered', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    await _pump(tester, form, const []);
    await tester.tap(find.byKey(const ValueKey('standalone-line-0-unit')));
    await tester.pumpAndSettle();
    expect(find.text('Drum'), findsNothing);
  });
}
