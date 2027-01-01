// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A records table is rows where its last columns fit and cards where they do
// not, and the window, the text size or a longer amount can change one into
// the other while a person works in it. Invariants: the selection, the sort,
// the row the arrows stand on with the keyboard, and the place in the list
// survive the change, both ways, in a table that fills its page and in one
// whose page scrolls; a list that stands at its top stays there; and the
// row's menu leaves all of it alone.
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/mouse.dart';
import '../../../helpers/pump_app.dart';
import '../../../ux/experience_guards.dart' show loadRealFonts;

typedef _Bill = ({String id, String who, String total});

List<_Bill> _bills(int count) => [
  for (var i = 0; i < count; i++) (id: '$i', who: 'Supplier $i', total: '€${1000 + i}.00'),
];

/// The rows and the window of one test, which it may change while the table stands, at twice the text size.
class _Desk {
  _Desk({this.width = 700, this.inPage = false});

  List<_Bill> bills = _bills(120);
  double width;

  /// Whether the table is a part of a page that scrolls.
  final bool inPage;

  Widget get _table => RecordsTable<_Bill>(
    tableId: 'place',
    rows: bills,
    keyOf: (b) => b.id,
    nameOf: (b) => b.who,
    searchText: (b) => b.who,
    onOpen: (_) {},
    empty: const Text('none'),
    bulkActions: [RecordBulkAction(id: 'pay', label: (n) => 'Pay $n', icon: Icons.payments, onRun: (_) {})],
    rowActions: (_) => [RecordAction(id: 'copy', label: 'Copy', icon: Icons.copy, onRun: (_) {})],
    cardBuilder: (_, b) => ListTile(title: Text(b.who), subtitle: Text(b.total)),
    columns: [
      RecordColumn(id: 'who', label: 'Supplier', hideable: false, sortKey: (b) => b.who, cell: (_, b) => Text(b.who)),
      RecordColumn(
        id: 'total',
        label: 'Total',
        kind: RecordColumnKind.number,
        rank: 0,
        sortKey: (b) => b.total,
        cell: (_, b) => Text(b.total),
      ),
    ],
  );

  Future<void> pump(WidgetTester tester) async {
    await pumpApp(
      tester,
      Scaffold(body: inPage ? ListView(children: [const SizedBox(height: 200), _table]) : _table),
      size: Size(width, 900),
      textScale: 2,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

Finder _k(String key) => find.byKey(ValueKey(key));
Finder _row(String id) => _k('records-row-$id');
Finder _card(String id) => _k('records-card-$id');

/// The amount no column of this table has the room for, at twice the text size.
const _long = 'CHF 1,234,567,891,234,567.89';

/// The record the person sees first under the header (the row) or the filter (the card).
String _first(WidgetTester tester, {required bool cards}) {
  final top = cards
      ? tester.getRect(find.byType(Scrollable).last).top
      : tester.getRect(_k('records-keys')).bottom;
  final prefix = cards ? 'records-card-' : 'records-row-';
  final seen = [
    for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && RegExp('^$prefix\\d+\$').hasMatch((w.key! as ValueKey<String>).value)).evaluate())
      if (tester.getRect(find.byWidget(e.widget)) case final rect when rect.top >= top - 1)
        (rect.top, (e.widget.key! as ValueKey<String>).value.substring(prefix.length)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return seen.first.$2;
}

bool _inWindow(WidgetTester tester, Finder finder) =>
    finder.evaluate().isNotEmpty && finder.hitTestable().evaluate().isNotEmpty;

/// The id of the row the arrows stand on, as the keyboard shows it.
String? _stoodOn(WidgetTester tester) =>
    tester.widgetList<RecordRow<_Bill>>(find.byType(RecordRow<_Bill>)).where((r) => r.focused).firstOrNull?.row.id;

/// Whether the keyboard stands on the card [id].
bool _keysOn(String id) {
  var found = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
    found = e.widget.key == ValueKey('records-card-$id');
    return !found;
  });
  return found;
}

void main() {
  setUpAll(loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a longer amount turns the rows into cards and back: the same records stand first', (tester) async {
    final desk = _Desk();
    await desk.pump(tester);
    await tester.drag(_k('records-rows'), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final first = _first(tester, cards: false);
    expect(int.parse(first), greaterThan(30));

    desk.bills = [...desk.bills, (id: '120', who: 'Supplier 120', total: _long)];
    await desk.pump(tester);
    expect(find.byType(RecordRow<_Bill>), findsNothing);
    expect(_first(tester, cards: true), first);

    desk.bills = _bills(120);
    await desk.pump(tester);
    expect(_card(first), findsNothing);
    expect(_first(tester, cards: false), first);
  });

  testWidgets('a list at its top stays there, with what stands above it', (tester) async {
    final desk = _Desk();
    await desk.pump(tester);
    desk.bills = [...desk.bills, (id: '120', who: 'Supplier 120', total: _long)];
    await desk.pump(tester);
    expect(_first(tester, cards: true), '0');
    expect(_k('records-filter').hitTestable(), findsOneWidget);
    desk.bills = _bills(120);
    await desk.pump(tester);
    expect(_first(tester, cards: false), '0');
    expect(_k('records-filter').hitTestable(), findsOneWidget);
  });

  testWidgets('a table inside a page that scrolls keeps its place in the page', (tester) async {
    final desk = _Desk(inPage: true)..bills = _bills(60);
    await desk.pump(tester);
    await tester.drag(_row('5'), const Offset(0, -1900));
    await tester.pumpAndSettle();
    final seen = [
      for (var i = 0; i < 60; i++)
        if (_inWindow(tester, _row('$i')) && tester.getRect(_row('$i')).top >= 0) '$i',
    ];
    expect(int.parse(seen.first), greaterThan(10));
    desk.bills = [...desk.bills, (id: '60', who: 'Supplier 60', total: _long)];
    await desk.pump(tester);
    expect(tester.getRect(_card(seen.first)).top, closeTo(0, 1));
    desk.bills = _bills(60);
    await desk.pump(tester);
    expect(tester.getRect(_row(seen.first)).top, closeTo(0, 1));
  });

  testWidgets('a narrower window and the menu of a row, at twice the text size, leave selection, sort, keyboard and place', (
    tester,
  ) async {
    final mouse = await connectMouse(tester);
    final desk = _Desk(width: 1280);
    await desk.pump(tester);
    await tester.tap(_k('records-sort-total'));
    await tester.pumpAndSettle();
    await tester.tap(_k('records-sort-total'));
    await tester.pumpAndSettle();
    await tester.drag(_k('records-rows'), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final first = _first(tester, cards: false);
    // the last of them by the amount, downwards: 119 stands on top
    final here = '${int.parse(first) - 3}';
    await hoverOver(tester, mouse, _row(here));
    await tester.tap(find.descendant(of: _row(here), matching: find.byType(Checkbox)));
    await tester.tap(find.descendant(of: _row(here), matching: find.text('Supplier $here')));
    await tester.pumpAndSettle();
    expect(_stoodOn(tester), here);

    void asBefore(String when) {
      final row = tester.widget<RecordRow<_Bill>>(_row(here));
      expect((row.selected, row.focused), (true, true), reason: when);
      expect(_inWindow(tester, _row(here)), isTrue, reason: when);
      expect(_first(tester, cards: false), first, reason: when);
      expect(
        find.descendant(of: _k('records-sort-total'), matching: find.byIcon(Icons.arrow_downward)),
        findsOneWidget,
        reason: when,
      );
    }

    for (final width in const [1024.0, 820.0]) {
      desk.width = width;
      await desk.pump(tester);
      asBefore('at $width px');
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(_k('records-action-copy'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_k('records-action-copy'), findsNothing);
      asBefore('after the menu, at $width px');
    }

    desk.width = 560;
    await desk.pump(tester);
    expect(find.byType(RecordRow<_Bill>), findsNothing);
    expect(_inWindow(tester, _card(here)), isTrue, reason: 'the card of the row the arrows stood on');
    expect(tester.widget<Checkbox>(_k('records-card-tick-$here')).value, isTrue);
    expect(_keysOn(here), isTrue, reason: 'the keyboard stands on it');

    desk.width = 1280;
    await desk.pump(tester);
    final back = tester.widget<RecordRow<_Bill>>(_row(here));
    expect((back.selected, back.focused), (true, true), reason: 'in the wide window again');
    expect(_inWindow(tester, _row(here)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_stoodOn(tester), '${int.parse(here) - 1}', reason: 'the arrows go on from there');
  });

  testWidgets('the keyboard far down the cards: the record it stood on is brought into view', (tester) async {
    await connectMouse(tester);
    final desk = _Desk(width: 900);
    await desk.pump(tester);
    await tester.drag(_k('records-rows'), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final first = int.parse(_first(tester, cards: false));
    // the last row of the window: as cards, twice as high, it would stand below it
    var last = first;
    while (_inWindow(tester, _row('${last + 1}'))) {
      last++;
    }
    await tester.tap(find.text('Supplier ${last - 1}'));
    await tester.pumpAndSettle();
    desk.width = 560;
    await desk.pump(tester);
    expect(_inWindow(tester, _card('${last - 1}')), isTrue);
    expect(_keysOn('${last - 1}'), isTrue);
  });
}
