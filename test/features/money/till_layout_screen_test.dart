// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till layout editor at 390, 1024 and 1440, on the Demo's own store (the server's rules): a till without a
// layout starts from a template; a calculator is added and moved with the buttons, never only by dragging; a step that
// would not fit is disabled; the draft is saved and published; a save over a version another editor moved is refused in
// words.
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_screen.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart' show tillPassesOfferedProvider;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _till = 'till-1';

Future<void> _open(WidgetTester tester, DemoTillLayouts store, Size size, {List<TillBoard>? boards, bool passes = false}) async {
  await pumpApp(
    tester,
    const TillLayoutScreen(workspaceId: 'ws-1', tillId: _till, tillName: 'Front counter'),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      tillLayoutPortProvider.overrideWithValue(store),
      if (boards != null) connectedTillBoardsProvider('ws-1').overrideWith((ref) async => boards),
      tillPassesOfferedProvider.overrideWithValue(passes),   // #4578
    ],
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  // #4578 -- the studio's passes are offered to a layout only while the business's session passes are on
  for (final passes in const [true, false]) {
    testWidgets('the catalogue ${passes ? 'offers' : 'does not offer'} the passes tile while the passes are ${passes ? 'on' : 'off'}',
        (tester) async {
      await _open(tester, DemoTillLayouts(), const Size(1024, 900), passes: passes);
      await _tap(tester, const ValueKey('till-layout-template-bakery'));
      await tester.pump(const Duration(milliseconds: 600)); // the editor is in place before Add is pressed
      await _tap(tester, const ValueKey('till-layout-add'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('till-layout-add-calculator')), findsOneWidget);
      // the catalogue builds its tiles as they scroll in: scroll to its end before judging the last kind
      final list = find.ancestor(of: find.byKey(const ValueKey('till-layout-add-calculator')), matching: find.byType(Scrollable)).first;
      await tester.drag(list, const Offset(0, -2000));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const ValueKey('till-layout-add-studio_passes')), passes ? findsOneWidget : findsNothing);
    });
  }

  for (final size in const [Size(390, 800), Size(1024, 900), Size(1440, 900)]) {
    group('the layout editor at ${size.width.toInt()}', () {
      testWidgets('a bakery layout with a calculator is built with buttons, saved and published', (tester) async {
        final store = DemoTillLayouts();
        await _open(tester, store, size);
        expect(find.text(_en.tillLayoutStartFrom), findsOneWidget);
        await _tap(tester, const ValueKey('till-layout-template-bakery'));
        // Publish waits for a saved draft
        expect(tester.widget<FilledButton>(find.byKey(const ValueKey('till-layout-publish'))).onPressed, isNull);

        // the desk grid has room beside the keypad
        await _tap(tester, const ValueKey('till-layout-size'));
        await tester.tap(find.text(_en.tillLayoutSizeDesk));
        await tester.pump(const Duration(milliseconds: 300));
        await _tap(tester, const ValueKey('till-layout-add'));
        await tester.ensureVisible(find.byKey(const ValueKey('till-layout-add-calculator')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('till-layout-add-calculator')));
        await tester.pumpAndSettle();
        // on the canvas (a wide window also shows it in the preview beside it)
        expect(
          find.descendant(of: find.byKey(const ValueKey('till-layout-canvas')), matching: find.text(_en.tillLayoutKindCalculator)),
          findsOneWidget,
        );

        // the new calculator is selected: a step off the grid is disabled, a free step moves it
        final up = tester.widget<IconButton>(find.byKey(const ValueKey('till-layout-step-up')));
        expect(up.onPressed, isNull, reason: 'the calculator sits on the top row');
        final down = tester.widget<IconButton>(find.byKey(const ValueKey('till-layout-step-down')));
        if (down.onPressed != null) await _tap(tester, const ValueKey('till-layout-step-down'));

        await _tap(tester, const ValueKey('till-layout-save'));
        await tester.pump(const Duration(milliseconds: 300));
        final draft = await store.draft('ws-1', _till);
        expect(draft?.version, 1);
        final kinds = {for (final c in draft!.pages.first.grids[TillLayoutSize.desk]!.cells) c.kind};
        expect(kinds, containsAll([TillWidgetKind.keypad, TillWidgetKind.calculator]));

        // a layout of templates holds no item key yet: publishing it asks first
        await _tap(tester, const ValueKey('till-layout-publish'));
        await _tap(tester, const ValueKey('till-layout-publish-confirm'));
        await tester.pump(const Duration(milliseconds: 300));
        expect((await store.published('ws-1', _till))?.version, 1);
      });

      // #4600 -- the tablet laid out tall: the turned grid starts from the tablet's, and is kept once it is changed
      testWidgets('the tablet is laid out tall from its wide grid turned; the desk is only wide', (tester) async {
        final store = DemoTillLayouts();
        await _open(tester, store, size);
        await _tap(tester, const ValueKey('till-layout-template-retail'));
        await _tap(tester, const ValueKey('till-layout-size'));
        await tester.tap(find.text(_en.tillLayoutSizeTablet));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('till-layout-turned-note')), findsNothing, reason: 'the tablet held wide is its own grid');
        await _tap(tester, const ValueKey('till-layout-orientation'));
        expect(find.byKey(const ValueKey('till-layout-turned-note')), findsOneWidget, reason: 'not laid out tall yet');

        // a cell of the turned grid taken off: the grid is the page's own now
        await _tap(tester, const ValueKey('till-layout-cell-0'));
        // on a phone the cell's tools sit at the bottom of the list: brought up from under the add button first
        await tester.ensureVisible(find.byKey(const ValueKey('till-layout-remove')));
        await tester.drag(find.byType(ListView).first, const Offset(0, -200));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('till-layout-remove')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('till-layout-turned-note')), findsNothing, reason: 'changed: it is the page\'s own now');
        await _tap(tester, const ValueKey('till-layout-save'));
        await tester.pump(const Duration(milliseconds: 300));
        final page = (await store.draft('ws-1', _till))!.pages.first;
        final tall = page.grids[TillLayoutSize.tabletTall]!;
        final wide = page.grids[TillLayoutSize.tablet]!;
        expect([tall.cols, tall.rows], [wide.rows, wide.cols], reason: 'the wide grid turned');
        expect(tall.cells, hasLength(wide.cells.length - 1), reason: 'the turned grid lost one cell, the wide one none');
        expect(page.grids.containsKey(TillLayoutSize.phoneWide), isFalse, reason: 'a turned grid never edited is not stored');

        // the desk is only wide
        await _tap(tester, const ValueKey('till-layout-size'));
        await tester.tap(find.text(_en.tillLayoutSizeDesk));
        await tester.pump(const Duration(milliseconds: 300));
        final orientation = tester.widget<IconButton>(find.byKey(const ValueKey('till-layout-orientation')));
        expect(orientation.isSelected, isFalse, reason: 'held wide');
        expect(orientation.onPressed, isNull, reason: 'the desk is not laid out tall');
      });

      testWidgets('a save over a version another editor moved is refused in words', (tester) async {
        final store = DemoTillLayouts();
        await _open(tester, store, size);
        await _tap(tester, const ValueKey('till-layout-template-retail'));
        // another editor saves first: this editor's version 0 is stale now
        await store.save('ws-1', requestId: 'other-2', tillId: _till,
            layout: const TillLayout(name: 'Front counter', pages: [TillPage(name: 'Sale', grids: {TillLayoutSize.phone: TillGrid(cols: 4, rows: 4)})]),
            expectedVersion: 0);
        await _tap(tester, const ValueKey('till-layout-save'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(_en.tillLayoutStale), findsOneWidget);
      });
    });
  }

  testWidgets("a layout is copied as another till's draft, which keeps its own version", (tester) async {
    final store = DemoTillLayouts();
    await pumpApp(
      tester,
      const TillLayoutScreen(workspaceId: 'ws-1', tillId: _till, tillName: 'Front counter'),
      overrides: [
        ...standardTestOverrides(),
        tillLayoutPortProvider.overrideWithValue(store),
        tillDrawerProvider('ws-1').overrideWith((ref) async => const [
          DrawerTill(id: _till, name: 'Front counter', active: true),
          DrawerTill(id: 'till-2', name: 'Bakery counter', active: true),
        ]),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _tap(tester, const ValueKey('till-layout-template-bakery'));
    await _tap(tester, const ValueKey('till-layout-copy'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('till-layout-copy-$_till')), findsNothing, reason: 'not onto itself');
    await tester.tap(find.byKey(const ValueKey('till-layout-copy-till-2')));
    await tester.pumpAndSettle();
    final copied = await store.draft('ws-1', 'till-2');
    expect(copied?.name, 'Bakery counter');
    expect(copied?.pages.first.grids[TillLayoutSize.desk]?.cells.any((c) => c.kind == TillWidgetKind.keypad), isTrue);
    expect(find.text(_en.tillLayoutCopied('Bakery counter')), findsOneWidget);
  });

  testWidgets('#4543 a layout with nothing to sell says so before it is published, and is published once confirmed', (tester) async {
    final store = DemoTillLayouts();
    final grid = TillGrid(cols: 4, rows: 6, cells: [
      TillCell(kindWire: TillWidgetKind.basket.wire, col: 0, row: 0, colSpan: 2, rowSpan: 2),
      TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 2, row: 0, params: const {tillCellFunctionParam: 'pay_cash'}),
    ]);
    await tester.runAsync(() => store.save('ws-1', requestId: 'r1', tillId: _till, expectedVersion: 0,
        layout: TillLayout(name: 'Pay only', pages: [TillPage(name: 'Sale', grids: {for (final s in TillLayoutSize.values) s: grid})])));
    await pumpApp(
      tester,
      const TillLayoutScreen(workspaceId: 'ws-1', tillId: _till, tillName: 'Front counter'),
      overrides: [...standardTestOverrides(), tillLayoutPortProvider.overrideWithValue(store)],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _tap(tester, const ValueKey('till-layout-publish'));
    expect(find.text(_en.tillLayoutNothingToSell), findsOneWidget);
    await _tap(tester, const ValueKey('till-layout-publish-cancel'));
    expect(await store.published('ws-1', _till), isNull, reason: 'cancelled: nothing is published');
    await _tap(tester, const ValueKey('till-layout-publish'));
    await _tap(tester, const ValueKey('till-layout-publish-confirm'));
    await tester.pump(const Duration(milliseconds: 300));
    expect((await store.published('ws-1', _till))?.version, 1);
  });

  testWidgets('a reset, once confirmed, takes the till back to its generated keys', (tester) async {
    final store = DemoTillLayouts();
    await pumpApp(
      tester,
      const TillLayoutScreen(workspaceId: 'ws-1', tillId: _till, tillName: 'Front counter'),
      overrides: [...standardTestOverrides(), tillLayoutPortProvider.overrideWithValue(store)],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _tap(tester, const ValueKey('till-layout-template-bakery'));
    await _tap(tester, const ValueKey('till-layout-reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('till-layout-reset-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('till-layout-template-bakery')), findsNothing, reason: 'cancelled: the layout stays');
    await _tap(tester, const ValueKey('till-layout-reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('till-layout-reset-confirm')));
    await tester.pumpAndSettle();
    expect(await store.draft('ws-1', _till), isNull);
    expect(await store.published('ws-1', _till), isNull);
    expect(find.text(_en.tillLayoutResetDone), findsOneWidget);
    expect(find.byKey(const ValueKey('till-layout-template-bakery')), findsOneWidget, reason: 'back to choosing a start');
  });

  // #4452 -- the editor of a till with a board says when a layout is larger than a board draws
  TillLayout pages(int n) => TillLayout(
    name: 'Front counter',
    pages: [
      for (var p = 0; p < n; p++)
        TillPage(
          name: 'P$p',
          grids: const {TillLayoutSize.tablet: TillGrid(cols: 2, rows: 2, cells: [TillCell(kindWire: 'basket', col: 0, row: 0, colSpan: 2, rowSpan: 2)])},
        ),
    ],
  );
  const board = TillBoard(
    id: 'b1',
    tillId: _till,
    tillName: 'Front counter',
    deviceId: '22222222-2222-4222-8222-222222222222',
    profile: BoardProfile.e32r40t,
    fingerprint: 'CD34-EF56',
    firmware: '1.0.3',
    status: TillBoardStatus.paired,
  );
  Future<void> openWith(WidgetTester tester, int n, List<TillBoard> boards) async {
    final store = DemoTillLayouts();
    await store.save('ws-1', requestId: 'r1', tillId: _till, layout: pages(n), expectedVersion: 0);
    await _open(tester, store, const Size(1024, 900), boards: boards);
  }

  testWidgets('#4452 a till with a board: a layout larger than a board draws says so', (tester) async {
    await openWith(tester, 7, [board]);
    expect(find.text(_en.tillLayoutBoardOver(6, 24)), findsOneWidget);
  });

  testWidgets('#4452 a till without a board: nothing to say', (tester) async {
    await openWith(tester, 7, const []);
    expect(find.byKey(const ValueKey('till-layout-board-over')), findsNothing);
  });

  testWidgets('#4452 a layout a board draws whole: nothing to say', (tester) async {
    await openWith(tester, 6, [board]);
    expect(find.byKey(const ValueKey('till-layout-board-over')), findsNothing);
  });
}
