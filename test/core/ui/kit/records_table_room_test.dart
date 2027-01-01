// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a records table does with the room it has. Invariants: head and value
// of a column stand on one edge, sorted or not; words that do not fit end in
// "…" and are whole for the pointer, a finger, the keyboard and a screen
// reader; a column that had to go is still said by each row's menu, one the
// person hid is not; a state is one pill on one line and a second state goes
// before it; and there is one scroll, the page's: what stands above the rows
// scrolls away with them, the header stays, and a table inside a page that
// scrolls is as high as its rows.
import 'package:deskilo/core/storage/prefs_stores.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/figures_whole.dart';
import '../../../helpers/mouse.dart';
import '../../../helpers/pump_app.dart';
import '../../../ux/experience_guards.dart' show loadRealFonts;

const _long = 'Papierhaus am Marktplatz GmbH & Co. KG, Zweigstelle Hamburg-Altona';
const _note = 'Ring twice, then wait at the gate of the yard';

typedef _Order = ({String id, String who, String note, String state, String paid, String total});

_Order _order(int i, {String who = 'Müller', String note = '', String total = '€1,850.00'}) =>
    (id: '$i', who: who, note: note, state: 'Partly delivered', paid: 'Not paid', total: total);

Widget _table(
  List<_Order> rows, {
  bool actions = true,
  Widget? above,
  void Function(_Order)? onOpen,
  List<RecordColumn<_Order>> more = const [],
}) => RecordsTable<_Order>(
  tableId: 'room',
  columnStore: const PrefsStringStore('records_columns_room'),
  rows: rows,
  keyOf: (o) => o.id,
  nameOf: (o) => 'Order ${o.id}',
  searchText: (o) => o.who,
  onOpen: onOpen ?? (_) {},
  above: above,
  cardBuilder: (_, o) => Text(o.who),
  empty: const Text('none', key: ValueKey('nothing')),
  rowActions: actions
      ? (_) => [RecordAction(id: 'copy', label: 'Copy', icon: Icons.copy, onRun: (_) {})]
      : null,
  columns: [
    RecordColumn(id: 'who', label: 'Customer', flex: 3, hideable: false, sortKey: (o) => o.who, cell: (_, o) => Text(o.who)),
    RecordColumn(id: 'note', label: 'Note', rank: 3, cell: (_, o) => Text(o.note)),
    RecordColumn(
      id: 'state',
      label: 'State',
      kind: RecordColumnKind.state,
      rank: 1,
      sortKey: (o) => o.state,
      cell: (_, o) => StatusChip(label: o.state, tone: StatusTone.info),
    ),
    RecordColumn(id: 'paid', label: 'Payment', rank: 2, cell: (_, o) => Text(o.paid)),
    RecordColumn(id: 'total', label: 'Total', kind: RecordColumnKind.number, rank: 0, sortKey: (o) => o.total, cell: (_, o) => Text(o.total)),
    RecordColumn(id: 'open', label: 'Open', kind: RecordColumnKind.number, rank: 4, cell: (_, o) => Text('${o.total} open')),
    ...more,
  ],
);

/// A cell the table cannot read: a control of the list's own.
class _Answer extends StatelessWidget {
  const _Answer(this.id);

  final String id;

  @override
  Widget build(BuildContext context) =>
      TextButton(key: ValueKey('answer-$id'), onPressed: () {}, child: const Text('Answer'));
}

Finder _k(String key) => find.byKey(ValueKey(key));
Finder _inRow(String id, Finder f) => find.descendant(of: _k('records-row-$id'), matching: f);

Future<void> _pump(WidgetTester tester, Widget body, {Size size = const Size(1280, 800), double? textScale}) async {
  await pumpApp(tester, Scaffold(body: body), size: size, textScale: textScale);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('head and value', () {
    for (final width in const [700.0, 1280.0]) {
      testWidgets('stand on one edge at $width px, and the arrow of the sort order moves neither', (tester) async {
        await _pump(tester, _table([_order(1), _order(2, total: '€12,220.00')]), size: Size(width, 800));
        Rect head(String label) => tester.getRect(find.text(label));
        Rect value(String text) => tester.getRect(_inRow('1', find.text(text)));
        void sameEdges(String when) {
          expect(head('CUSTOMER').left, closeTo(value('Müller').left, 0.5), reason: 'words start with their head, $when');
          expect(head('STATE').left, closeTo(tester.getRect(_inRow('1', find.byType(StatusChip))).left, 0.5), reason: when);
          expect(head('TOTAL').right, closeTo(value('€1,850.00').right, 0.5), reason: 'figures end with their head, $when');
          if (find.text('OPEN').evaluate().isNotEmpty) {
            expect(head('OPEN').right, closeTo(value('€1,850.00 open').right, 0.5), reason: 'a head that sorts nothing, $when');
          }
        }

        sameEdges('unsorted');
        final before = head('TOTAL');
        await tester.tap(_k('records-sort-total'));
        await tester.pumpAndSettle();
        sameEdges('sorted');
        expect(head('TOTAL'), before);
        final arrow = tester.getRect(find.descendant(of: _k('records-sort-total'), matching: find.byIcon(Icons.arrow_upward)));
        expect(arrow.right, lessThan(head('TOTAL').left), reason: 'the arrow of figures stands on the inner side');
        final words = tester.getRect(find.descendant(of: _k('records-sort-who'), matching: find.byIcon(Icons.arrow_upward)));
        expect(words.left, greaterThan(head('CUSTOMER').right), reason: 'the arrow of words stands on the inner side');
      });
    }
  });

  testWidgets('a screen reader reads head, sort control and the whole of a cut value, each once', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _table([_order(1, who: _long, note: 'Two parts')]), size: const Size(760, 800));
    final sort = tester.getSemantics(_k('records-sort-total'));
    expect(sort, isSemantics(isButton: true, label: 'TOTAL', tooltip: 'Sort by Total'));
    final said = <String>[];
    void walk(SemanticsNode node) {
      if (node.label.isNotEmpty) said.add(node.label);
      expect(node.tooltip, isNot(_long), reason: 'the hover text is not read a second time');
      node.visitChildren((child) {
        walk(child);
        return true;
      });
    }

    walk(tester.getSemantics(find.byType(Scaffold)));
    expect(_long.allMatches(said.join('\n')), hasLength(1));
    expect(RegExp(r'€1,850\.00(?! open)').allMatches(said.join('\n')), hasLength(1));
    semantics.dispose();
  });

  testWidgets('a name that is cut ends in "…" on one line; the pointer shows it whole', (tester) async {
    final mouse = await connectMouse(tester);
    await _pump(tester, _table([_order(1, who: _long), _order(2)]), size: const Size(820, 800));
    final name = _inRow('1', find.text(_long));
    expect(figureProblems(tester, name), hasLength(1), reason: 'it does not fit');
    expect(tester.getSize(_k('records-row-1')).height, tester.getSize(_k('records-row-2')).height, reason: 'one line');
    expect(find.byTooltip(_long), findsOneWidget);
    expect(find.byTooltip('Müller'), findsNothing, reason: 'what is whole needs no second telling');
    await hoverOver(tester, mouse, name);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(_long), findsNWidgets(2));
  });

  testWidgets('a name beside a sign is cut the same way: its words are whole for the pointer and in the menu', (tester) async {
    await _pump(
      tester,
      RecordsTable<String>(
        tableId: 'signs',
        rows: const [_long, 'Müller'],
        keyOf: (r) => r,
        searchText: (r) => r,
        onOpen: (_) {},
        cardBuilder: (_, r) => Text(r),
        empty: const SizedBox.shrink(),
        columns: [
          RecordColumn(
            id: 'who',
            label: 'Customer',
            hideable: false,
            cell: (_, r) => Row(
              children: [
                const Icon(Icons.block, size: 18, semanticLabel: 'Closed'),
                Flexible(child: Text(r, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
          for (final id in const ['a', 'b', 'c'])
            RecordColumn(id: id, label: id, kind: RecordColumnKind.number, rank: 0, cell: (_, _) => const Text('CHF 1,234,567.89')),
        ],
      ),
      size: const Size(620, 800),
    );
    expect(find.byTooltip('Closed · $_long'), findsOneWidget);
    expect(find.byTooltip('Closed · Müller'), findsNothing);
    await tester.tap(_inRow(_long, _k('records-action-more')));
    await tester.pumpAndSettle();
    final said = find.descendant(of: _k('records-action-fact-who'), matching: find.text('Closed · $_long'));
    expect(said, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(said).didExceedMaxLines, isFalse);
    expect(_k('records-action-fact-a'), findsNothing, reason: 'an amount is whole in its cell');
  });

  testWidgets('a name beside a control of the list is cut the same way, whatever the table cannot read of the cell', (tester) async {
    final mouse = await connectMouse(tester);
    Widget beside(String name) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
        _Answer(name),
      ],
    );
    final named = RecordColumn<_Order>(id: 'person', label: 'Person', rank: 0, cell: (_, o) => beside(o.who));
    await _pump(tester, _table([_order(1, who: _long), _order(2)], more: [named]), size: const Size(840, 800));
    final name = _inRow('1', find.ancestor(of: _k('answer-$_long'), matching: find.byType(Row)).first);
    expect(figureProblems(tester, find.descendant(of: name, matching: find.text(_long))), hasLength(1), reason: 'it does not fit');
    expect(find.ancestor(of: _k('answer-$_long'), matching: find.byTooltip(_long)), findsOneWidget);
    expect(find.byTooltip('Müller'), findsNothing, reason: 'what is whole needs no second telling');
    expect(tester.takeException(), isNull, reason: 'the control has its room');
    await hoverOver(tester, mouse, _k('records-row-1'));
    await tester.tap(_inRow('1', _k('records-action-more')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _k('records-action-fact-person'), matching: find.text(_long)), findsOneWidget);
  });

  testWidgets('amounts under each other, one of them owed to the member in a currency with a long label, are whole', (tester) async {
    const owed = '-XAF 1,234,567,890.00 CFA';
    final balance = RecordColumn<_Order>(
      id: 'balance',
      label: 'Balance',
      kind: RecordColumnKind.number,
      rank: 0,
      cell: (_, o) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [Text(o.total), if (o.id == '1') const Text(owed)],
      ),
    );
    for (final (width, scale) in const [(620.0, 1.0), (840.0, 1.0), (1280.0, 2.0)]) {
      await _pump(tester, _table([_order(1, who: _long), _order(2)], more: [balance]), size: Size(width, 800), textScale: scale);
      expect(find.text(owed), findsOneWidget, reason: '$width px at ${scale}x');
      expect(figureProblems(tester, find.text(owed)), isEmpty, reason: '$width px at ${scale}x');
      expect(figureProblems(tester, find.text('€1,850.00')), isEmpty, reason: '$width px at ${scale}x');
      expect(tester.takeException(), isNull);
    }
  });

  group('what the table has no room for', () {
    const narrow = Size(620, 800);

    Future<void> menuSays(WidgetTester tester) async {
      await tester.pumpAndSettle();
      expect(find.descendant(of: _k('records-action-fact-note'), matching: find.text(_note)), findsOneWidget);
      expect(find.descendant(of: _k('records-action-fact-who'), matching: find.text(_long)), findsOneWidget);
      expect(_k('records-action-copy'), findsOneWidget, reason: 'above the actions, not in their place');
      expect(find.text('Note'), findsOneWidget);
    }

    testWidgets('a finger reaches it by ⋯ and by a long press', (tester) async {
      await _pump(tester, _table([_order(1, who: _long, note: _note)]), size: narrow);
      expect(find.text('NOTE'), findsNothing);
      expect(find.text(_note), findsNothing);
      await tester.tap(_inRow('1', _k('records-action-more')));
      await menuSays(tester);
      await tester.tapAt(const Offset(5, 790));
      await tester.pumpAndSettle();
      expect(_k('records-action-fact-note'), findsNothing);
      await tester.longPress(_k('records-row-1'));
      await menuSays(tester);
    });

    testWidgets('the keyboard reaches it by the context-menu key of the row the arrows stand on', (tester) async {
      await connectMouse(tester);
      await _pump(tester, _table([_order(0), _order(1, who: _long, note: _note)]), size: narrow);
      tester.widget<Focus>(_k('records-keys')).focusNode!.requestFocus();
      await tester.pump();
      while (!tester.widget<RecordRow<_Order>>(_k('records-row-1')).focused) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await menuSays(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_k('records-action-fact-note'), findsNothing);
    });

    testWidgets('a screen reader reads each with its label', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _table([_order(1, who: _long, note: _note)]), size: narrow);
      await tester.tap(_inRow('1', _k('records-action-more')));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(_k('records-action-fact-note')).label, 'Note\n$_note');
      semantics.dispose();
    });

    testWidgets('a row without actions has ⋯ for it, and none while everything is shown or the rest says nothing', (tester) async {
      await _pump(tester, _table([_order(1, who: _long, note: _note)], actions: false), size: narrow);
      await tester.tap(_inRow('1', _k('records-action-more')));
      await tester.pumpAndSettle();
      expect(_k('records-action-fact-note'), findsOneWidget);
      await tester.tapAt(const Offset(5, 790));
      await tester.pumpAndSettle();

      await _pump(tester, _table([_order(1, note: _note)], actions: false), size: const Size(1400, 800));
      expect(find.text(_note), findsOneWidget);
      expect(_k('records-action-more'), findsNothing);
    });

    testWidgets('a column the person hid is theirs to bring back: the menu does not say it', (tester) async {
      SharedPreferences.setMockInitialValues({'records_columns_room': 'note'});
      await _pump(tester, _table([_order(1, who: _long, note: _note)]));
      expect(find.text('NOTE'), findsNothing);
      await tester.tap(_inRow('1', _k('records-action-more')));
      await tester.pumpAndSettle();
      expect(_k('records-action-copy'), findsOneWidget);
      expect(_k('records-action-fact-note'), findsNothing);
    });
  });

  testWidgets('a state is one whole pill on one line; its second word goes before it', (tester) async {
    for (final (width, scale) in const [(620.0, 1.0), (840.0, 1.0), (1024.0, 2.0), (1280.0, 1.0), (1280.0, 2.0)]) {
      await _pump(tester, _table([_order(1, who: _long), _order(2)]), size: Size(width, 800), textScale: scale);
      final pills = find.byType(StatusChip);
      final said = '$width px at ${scale}x';
      if (find.text('PAYMENT').evaluate().isNotEmpty) expect(pills, findsNWidgets(2), reason: said);
      expect(figureProblems(tester, pills), isEmpty, reason: said);
      expect(figureProblems(tester, find.text('€1,850.00')), isEmpty, reason: said);
      expect(tester.takeException(), isNull, reason: said);
    }
    await _pump(tester, _table([_order(1, who: _long)]), size: const Size(620, 800), textScale: 1.5);
    expect(find.text('STATE'), findsOneWidget);
    expect(find.text('PAYMENT'), findsNothing);
  });

  testWidgets('a column of the list\'s own controls stays, and narrows, until its list gives it a rank', (tester) async {
    for (final rank in const [null, 9]) {
      final controls = RecordColumn<_Order>(id: 'answer', label: 'Answer', rank: rank, flex: 3, cell: (_, o) => _Answer(o.id));
      await _pump(tester, _table([_order(1, who: _long, note: _note)], more: [controls]), size: const Size(620, 800));
      expect(_inRow('1', _k('answer-1')), rank == null ? findsOneWidget : findsNothing);
      expect(figureProblems(tester, find.text('€1,850.00')), isEmpty);
      expect(find.text('€1,850.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(_inRow('1', _k('records-action-more')));
    await tester.pumpAndSettle();
    expect(_k('answer-1'), findsOneWidget, reason: 'a column that went is still reached');
  });

  testWidgets('words where a number is missing are cut, and take no column from the others', (tester) async {
    const withheld = 'You may not read the amounts of this order';
    await _pump(tester, _table([_order(1), _order(2, total: withheld)]), size: const Size(620, 800));
    expect(find.text('CUSTOMER'), findsOneWidget);
    expect(find.text('STATE'), findsOneWidget);
    expect(figureProblems(tester, find.text('€1,850.00')), isEmpty);
    expect(figureProblems(tester, find.text(withheld)), hasLength(1), reason: 'it stands there, and is cut');
    await tester.tap(_inRow('2', _k('records-action-more')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _k('records-action-fact-total'), matching: find.text(withheld)), findsOneWidget);
  });

  testWidgets('a window in which even the last columns do not fit shows the rows as cards', (tester) async {
    await _pump(tester, _table([_order(1, total: 'CHF 1,234,567.89')]), size: const Size(620, 1200), textScale: 3);
    expect(_k('records-card-1'), findsOneWidget);
    expect(find.byType(RecordRow<_Order>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('one scroll', () {
    final rows = [for (var i = 0; i < 60; i++) _order(i)];
    // more than half of the window: it is no box with a scroll of its own
    final doors = Container(key: const ValueKey('doors'), height: 500, alignment: Alignment.center, child: const Text('Suppliers'));

    testWidgets('the table has the height of the window: what stands above scrolls away, the header and the footer stay', (tester) async {
      await _pump(tester, _table(rows, above: doors), size: const Size(1280, 720));
      expect(tester.getRect(_k('doors')), const Rect.fromLTWH(0, 0, 1280, 500));
      final footer = tester.getRect(_k('records-footer'));
      expect(footer.bottom, closeTo(720, 0.5));

      await tester.drag(_k('records-rows'), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(_k('doors').hitTestable(), findsNothing);
      expect(_k('records-filter').hitTestable(), findsNothing);
      final head = tester.getRect(_k('records-keys'));
      expect(head.top, closeTo(0, 0.5), reason: 'the header stays on top');
      expect(find.text('TOTAL').hitTestable(), findsOneWidget);
      expect(tester.getRect(_k('records-footer')), footer);
      final shown = find.byType(RecordRow<_Order>).hitTestable().evaluate().length;
      expect(shown * tester.getSize(find.byType(RecordRow<_Order>).first).height, greaterThan(0.8 * (footer.top - head.bottom)));

      // the filter comes back to the keyboard that asks for it
      await tester.tap(find.byType(RecordRow<_Order>).hitTestable().at(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(_k('records-filter').hitTestable(), findsOneWidget);
    });

    testWidgets('over cards it scrolls away too, and the filter stays', (tester) async {
      await _pump(tester, _table(rows, above: doors), size: const Size(390, 844));
      final filter = tester.getTopLeft(_k('records-filter')).dy;
      expect(filter, greaterThan(500));
      await tester.drag(_k('records-card-0'), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(_k('doors').hitTestable(), findsNothing);
      expect(tester.getTopLeft(_k('records-filter')).dy, closeTo(filter - 500, 0.5));
      expect(find.byType(InkWell).hitTestable(), findsWidgets);
      expect(tester.getRect(_k('records-footer')).bottom, closeTo(844, 0.5));
    });

    testWidgets('no row shows through the header', (tester) async {
      await _pump(tester, _table(rows), size: const Size(1280, 720));
      await tester.drag(_k('records-rows'), const Offset(0, -330));
      await tester.pumpAndSettle();
      final head = tester.widget<ColoredBox>(
        find.ancestor(of: _k('records-keys'), matching: find.byType(ColoredBox)).first,
      );
      expect(head.color.a, 1);
      expect(head.color, Theme.of(tester.element(_k('records-keys'))).scaffoldBackgroundColor);
    });

    testWidgets('what stands above keeps its state and its place while the records are read, failed or none', (tester) async {
      final typed = TextEditingController();
      addTearDown(typed.dispose);
      final field = TextField(key: const ValueKey('own-filter'), controller: typed);
      Widget table(List<_Order> rows, RecordsState state) => RecordsTable<_Order>(
        tableId: 'room',
        rows: rows,
        state: state,
        keyOf: (o) => o.id,
        searchText: (o) => o.who,
        onOpen: (_) {},
        above: field,
        cardBuilder: (_, o) => Text(o.who),
        empty: const Text('none', key: ValueKey('nothing')),
        columns: [RecordColumn(id: 'who', label: 'Customer', hideable: false, cell: (_, o) => Text(o.who))],
      );
      await _pump(tester, table(rows, RecordsState.ready));
      await tester.tap(_k('own-filter'));
      await tester.pump();
      bool focused() => tester.widget<EditableText>(find.descendant(of: _k('own-filter'), matching: find.byType(EditableText))).focusNode.hasFocus;
      expect(focused(), isTrue);
      await _pump(tester, table(const [], RecordsState.ready));
      expect(_k('nothing'), findsOneWidget);
      expect(focused(), isTrue);
      await _pump(tester, table(const [], RecordsState.failed));
      expect(_k('records-failed'), findsOneWidget);
      expect(focused(), isTrue);
      await _pump(tester, table(rows, RecordsState.ready));
      expect(find.byType(RecordRow<_Order>), findsWidgets);
      expect(focused(), isTrue);
    });

    for (final width in const [390.0, 1280.0]) {
      testWidgets('inside a page that scrolls the table is as high as its rows at $width px: the page scrolls, no row is cut', (tester) async {
        final few = rows.take(14).toList();
        await _pump(
          tester,
          ListView(
            key: const ValueKey('page'),
            children: [_table(few), const SizedBox(key: ValueKey('after'), height: 40)],
          ),
          size: Size(width, 700),
        );
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(_k('after'), 300, scrollable: find.descendant(of: _k('page'), matching: find.byType(Scrollable)).first);
        await tester.pumpAndSettle();
        final last = _k(width < 600 ? 'records-card-13' : 'records-row-13');
        expect(last.hitTestable(), findsOneWidget);
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(tester.getRect(_k('records-footer')).top + 0.5));
        final inner = [
          for (final e in find.descendant(of: find.byType(RecordsTable<_Order>), matching: find.byType(Scrollable)).evaluate())
            if ((e as StatefulElement).state case final ScrollableState s
                when s.position.axis == Axis.vertical && s.position.maxScrollExtent > 0)
              s,
        ];
        expect(inner, isEmpty, reason: 'no scroll inside the scroll');
      });
    }

    testWidgets('inside a page that scrolls the arrows still bring the row they stand on into the window', (tester) async {
      await connectMouse(tester);
      await _pump(tester, ListView(children: [_table(rows)]), size: const Size(1280, 700));
      tester.widget<Focus>(_k('records-keys')).focusNode!.requestFocus();
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final row = tester.getRect(find.byWidgetPredicate((w) => w is RecordRow<_Order> && w.focused));
      expect(row.bottom, lessThanOrEqualTo(700.5));
      expect(row.top, greaterThanOrEqualTo(0));
      expect(tester.widgetList<RecordRow<_Order>>(find.byType(RecordRow<_Order>)).toList().indexWhere((r) => r.focused), greaterThan(30));
    });
  });
}
