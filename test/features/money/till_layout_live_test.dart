// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- every cell a till layout offers does something on the till: the total and the change follow the sale, the
// basket cell counts its lines, a suggested note pays the sale in cash, the scan field sits in its cell. The customer
// note and the studio's passes have nothing behind them yet: the catalogue does not offer them, the Studio template does
// not place them, and a saved cell of either stays empty.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_layout_templates.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_keys.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'till_phone_harness.dart' show openTillTool;

final _en = AppLocalizationsEn();
const _till = 'till-1';
const _milk = TillKey(id: 'demo-item-milk', name: 'Oat milk', unit: 'l');
const _scan = ValueKey('scan-probe');

TillCell _tool(
  TillWidgetKind k,
  int col,
  int row, {
  int colSpan = 2,
  int rowSpan = 1,
}) => TillCell(
  kindWire: k.wire,
  col: col,
  row: row,
  colSpan: colSpan,
  rowSpan: rowSpan,
);

/// A published layout of [_till]: the milk, the total, the basket, the cash notes, and [more].
Future<DemoTillLayouts> _published(List<TillCell> more) async {
  final store = DemoTillLayouts(items: {'demo-item-milk'});
  final grid = TillGrid(
    cols: 4,
    rows: 7,
    cells: [
      TillCell(
        kindWire: TillWidgetKind.itemKey.wire,
        col: 0,
        row: 0,
        params: tillItemKeyParams('demo-item-milk', 'Oat milk'),
      ),
      _tool(TillWidgetKind.totalDisplay, 0, 1),
      _tool(TillWidgetKind.basket, 2, 1, rowSpan: 2),
      _tool(TillWidgetKind.cashNotes, 0, 3, colSpan: 4),
      ...more,
    ],
  );
  final layout = TillLayout(
    name: 'Front',
    pages: [
      TillPage(
        name: 'Sale',
        grids: {for (final s in TillLayoutSize.values) s: grid},
      ),
    ],
  );
  final v = await store.save(
    'ws-1',
    requestId: 'r1',
    tillId: _till,
    layout: layout,
    expectedVersion: 0,
  );
  await store.publish(
    'ws-1',
    requestId: 'r2',
    tillId: _till,
    expectedVersion: v,
  );
  return store;
}

late TillSession _session;

/// The session's queue runs in the test's own time: a few frames carry a command through the Demo till.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The till's keys area over [store], a note paying through the session as the till screen does.
Future<void> _open(
  WidgetTester tester,
  DemoTillLayouts store,
  Size size, {
  bool on = true,
  List<TillKey> passes = const [],
}) async {
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
  _session = TillSession(port: till, workspaceId: 'ws-1');
  await pumpApp(
    tester,
    size: size,
    Scaffold(
      body: TillKeysOrLayout(
        tillId: _till,
        items: const AsyncValue.data([_milk]),
        session: _session,
        onTap: (k, _) =>
            unawaited(_session.add(itemId: k.id, name: k.name, unit: k.unit)),
        onPayCash: ([given]) {
          if (given != null) unawaited(_session.payCash(given));
        },
        scan: const SizedBox(key: _scan, height: 40),
      ),
    ),
    overrides: [
      ...standardTestOverrides(),
      tillLayoutPortProvider.overrideWithValue(store),
      tillLayoutsOnProvider.overrideWithValue(on),
      tillPortProvider.overrideWithValue(till),
      tillPassKeysProvider.overrideWith((ref, workspaceId) => passes),   // #4578
    ],
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  test('the catalogue offers only what the till has behind it; the Studio template places no passes', () {
    expect(
      [
        for (final k in TillWidgetKind.values)
          if (!k.onTill) k,
      ],
      [TillWidgetKind.studioPasses, TillWidgetKind.unknown],
    );
    final studio = TillLayoutTemplate.studio.build(
      'Desk',
      pageName: (p) => p.name,
    );
    final kinds = {
      for (final p in studio.pages)
        for (final g in p.grids.values)
          for (final c in g.cells) c.kind,
    };
    expect(kinds.every((k) => k.onTill), isTrue, reason: '$kinds');
    expect(validateTillLayout(studio, maxCells: 200), isEmpty);
  });

  // #4578 -- the passes tile: a key for each pass the till sells, rung up as its catalogue item; none composed, none shown
  testWidgets('the passes tile shows a key per pass and rings up its catalogue item', (tester) async {
    const ten = TillKey(id: 'demo-service-pass-ten', name: 'Carte 10 cours', unit: '', grossMinor: 12000);
    const trial = TillKey(id: 'demo-service-pass-trial', name: "Cours d'essai", unit: '', grossMinor: 1500);
    await _open(
      tester,
      await tester.runAsync(() => _published([_tool(TillWidgetKind.studioPasses, 0, 4, rowSpan: 2)])) as DemoTillLayouts,
      const Size(1024, 768),
      passes: const [ten, trial],
    );
    expect(find.byKey(const ValueKey('till-pass-demo-service-pass-trial')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('till-pass-demo-service-pass-ten')));
    await _settle(tester);
    expect([for (final l in _session.state.value.lines) (l.itemId, l.name)], [('demo-service-pass-ten', 'Carte 10 cours')]);
  });

  for (final size in const [Size(390, 844), Size(1024, 768), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets(
        'the total and the basket follow the sale; a suggested note pays it in cash and the change is said',
        (tester) async {
          await _open(
            tester,
            await tester.runAsync(() => _published(const []))
                as DemoTillLayouts,
            size,
          );
          expect(find.text(_en.tillLayoutBasketLines(0)), findsOneWidget);
          expect(
            find.text(_en.tillLayoutKindTotal),
            findsOneWidget,
            reason: 'nothing to pay yet',
          );
          expect(
            find.byKey(const ValueKey('till-layout-change')),
            findsNothing,
          );

          await tester.tap(find.text('Oat milk'));
          await _settle(tester);
          final draft = _session.state.value.draft!;
          expect(find.text(_en.tillLayoutBasketLines(1)), findsOneWidget);
          final total = tester
              .widget<Text>(find.byKey(const ValueKey('till-layout-total')))
              .data!;
          expect(total, isNot(_en.tillLayoutKindTotal));

          final notes = find.byWidgetPredicate(
            (w) => w is ActionChip && '${w.key}'.contains('till-layout-note-'),
          );
          await openTillTool(tester, TillWidgetKind.cashNotes);
          expect(notes, findsWidgets);
          final note = tester.widget<ActionChip>(notes.last);
          final given = int.parse(
            RegExp(r'note-(\d+)').firstMatch('${note.key}')!.group(1)!,
          );
          expect(given, greaterThanOrEqualTo(draft.totals.grossMinor));
          await tester.ensureVisible(notes.last);
          await tester.tap(notes.last);
          await _settle(tester);
          expect(
            _session.state.value.sold,
            isNotNull,
            reason: 'the note paid the sale in cash',
          );
          expect(_session.state.value.change, given - draft.totals.grossMinor);
          expect(
            find.byKey(const ValueKey('till-layout-change')),
            findsOneWidget,
          );
          expect(notes, findsNothing, reason: 'a made sale takes no note');
        },
      );

      testWidgets(
        'the scan field sits in the layout\'s scan cell; the note cell sets the customer\'s note, a passes cell stays empty',
        (tester) async {
          await _open(
            tester,
            await tester.runAsync(
              () => _published([
                _tool(TillWidgetKind.scanField, 0, 4, colSpan: 4),
                _tool(TillWidgetKind.customerNote, 0, 5),
                _tool(TillWidgetKind.studioPasses, 2, 5, rowSpan: 2),
              ]),
            ) as DemoTillLayouts,
            size,
          );
          final scan = find.byKey(_scan);
          expect(scan, findsOneWidget);
          expect(
            find.ancestor(
              of: scan,
              matching: find.byKey(const ValueKey('till-layout-keys')),
            ),
            findsOneWidget,
            reason: 'in its cell',
          );
          expect(find.text(_en.tillLayoutKindPasses), findsNothing);

          // #4583 -- the note cell: its action opens the note, saved it goes with the sale's draft
          await tester.tap(find.text('Oat milk'));
          await _settle(tester);
          await openTillTool(tester, TillWidgetKind.customerNote);
          final edit = find.byKey(const ValueKey('till-note-edit'));
          expect(edit, findsOneWidget);
          await tester.ensureVisible(edit);
          await tester.tap(edit);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('till-note-field')),
              matching: find.byType(TextField),
            ),
            'Gift wrap',
          );
          await tester.tap(find.byKey(const ValueKey('till-note-save')));
          await tester.pumpAndSettle();
          await _settle(tester);
          expect(_session.state.value.draft!.note, 'Gift wrap');
          expect(find.byKey(const ValueKey('till-note-text')), findsOneWidget);
        },
      );

      testWidgets(
        'a layout without a scan cell, and the generated keys, keep the scan field above the keys',
        (tester) async {
          await _open(
            tester,
            await tester.runAsync(() => _published(const []))
                as DemoTillLayouts,
            size,
          );
          expect(find.byKey(_scan), findsOneWidget);
          expect(
            find.ancestor(
              of: find.byKey(_scan),
              matching: find.byKey(const ValueKey('till-layout-keys')),
            ),
            findsNothing,
          );
          await _open(tester, DemoTillLayouts(), size, on: false);
          expect(find.byKey(_scan), findsOneWidget);
          expect(find.byKey(const ValueKey('till-keys')), findsOneWidget);
        },
      );
    });
  }
}
