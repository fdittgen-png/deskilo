// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 (desk K1) — the records table: sort, filter, chips with counts, a
// footer with one total per currency of its stated scope, selection by
// stable keys (a sort, a new row, a filter, a reload never move it to
// another record), the bulk bar, the keyboard, the row's actions on the
// secondary click, the three states, and cards on a phone.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/storage/prefs_stores.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/core/ui/kit/row_menu.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/mouse.dart';
import '../../../helpers/pump_app.dart';

typedef _Rec = ({
  String id,
  String name,
  int cents,
  String currency,
  bool late,
});

const _a = (id: 'a', name: 'Ada', cents: 1000, currency: 'EUR', late: true);
const _b = (id: 'b', name: 'Bruno', cents: 2000, currency: 'CHF', late: false);
const _c = (id: 'c', name: 'Chiara', cents: 500, currency: 'EUR', late: true);

Finder _k(String key) => find.byKey(ValueKey(key));

class _Host extends StatefulWidget {
  const _Host({
    required this.rows,
    this.state = RecordsState.ready,
    this.complete = true,
    this.onBulk,
    this.onOpen,
    this.onAction,
    this.moreChips = 0,
  });

  /// Chips beside the one of the late records.
  final int moreChips;

  final List<_Rec> rows;
  final RecordsState state;
  final bool complete;
  final void Function(Set<String>)? onBulk;
  final void Function(_Rec)? onOpen;
  final void Function(_Rec)? onAction;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  Widget build(BuildContext context) => RecordsTable<_Rec>(
    tableId: 'test',
    rows: widget.rows,
    keyOf: (r) => r.id,
    state: widget.state,
    onRetry: () {},
    complete: widget.complete,
    columnStore: const PrefsStringStore('records_columns_test'),
    columns: [
      RecordColumn(
        id: 'name',
        label: 'Name',
        hideable: false,
        sortKey: (r) => r.name,
        cell: (_, r) => Text(r.name),
      ),
      RecordColumn(
        id: 'amount',
        label: 'Amount',
        kind: RecordColumnKind.number,
        sortKey: (r) => r.cents,
        cell: (_, r) => Text('${r.cents} ${r.currency}'),
      ),
    ],
    searchText: (r) => r.name,
    nameOf: (r) => r.name,
    chips: [
      RecordChip(id: 'late', label: 'Late', keeps: (r) => r.late),
      for (var i = 0; i < widget.moreChips; i++) RecordChip(id: 'more-$i', label: 'One of many $i', keeps: (_) => true),
    ],
    amountOf: (r) => (currency: r.currency, minor: r.cents),
    formatAmount: (c, m) => '$m $c',
    onOpen: widget.onOpen ?? (_) {},
    rowActions: (r) => [
      RecordAction(
        id: 'remind',
        label: 'Remind',
        icon: Icons.notifications_outlined,
        onRun: widget.onAction ?? (_) {},
      ),
      RecordAction(
        id: 'void',
        label: 'Void',
        icon: Icons.block,
        destructive: true,
        unavailable: 'Issued today',
        onRun: (_) {},
      ),
    ],
    bulkActions: [
      RecordBulkAction(
        id: 'export',
        label: (n) => 'Export $n',
        icon: Icons.download,
        onRun: widget.onBulk ?? (_) {},
      ),
    ],
    cardBuilder: (_, r) => Card(child: Text('card ${r.name}')),
    empty: const Text('Nothing yet', key: ValueKey('records-empty')),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget host, {
  Size size = const Size(1200, 800),
}) async {
  SharedPreferences.setMockInitialValues({});
  await pumpApp(tester, Scaffold(body: host), size: size);
  await tester.pumpAndSettle();
}

/// Waits for the table to settle after the person's [act].
Future<void> _settled(WidgetTester tester, Future<void> act) async {
  await act;
  await tester.pumpAndSettle();
}

List<String> _order(WidgetTester tester) => [
  for (final e in find.byType(Text).evaluate())
    if ((e.widget as Text).data case final t?
        when ['Ada', 'Bruno', 'Chiara'].contains(t))
      t,
];

void main() {
  testWidgets('a click on a header sorts, a second reverses', (tester) async {
    await _pump(tester, const _Host(rows: [_b, _c, _a]));
    await tester.tap(_k('records-sort-name'));
    await tester.pumpAndSettle();
    expect(_order(tester), ['Ada', 'Bruno', 'Chiara']);
    await tester.tap(_k('records-sort-name'));
    await tester.pumpAndSettle();
    expect(_order(tester), ['Chiara', 'Bruno', 'Ada']);
  });

  testWidgets('typing filters; / goes to the filter; a chip keeps its rows '
      'and says how many', (tester) async {
    await _pump(tester, const _Host(rows: [_a, _b, _c]));
    expect(find.text('Late 2'), findsOneWidget);
    await tester.tap(_k('records-row-a'));
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(
      tester.widget<TextField>(_k('records-filter')).focusNode!.hasFocus,
      isTrue,
    );
    await tester.enterText(_k('records-filter'), 'br');
    await tester.pumpAndSettle();
    expect(_order(tester), ['Bruno']);
    await tester.enterText(_k('records-filter'), '');
    await tester.tap(_k('records-chip-late'));
    await tester.pumpAndSettle();
    expect(_order(tester), ['Ada', 'Chiara']);
  });

  testWidgets('the footer totals per currency, never across, and says what '
      'it adds up', (tester) async {
    await _pump(tester, const _Host(rows: [_a, _b, _c]));
    expect(_k('records-total-EUR'), findsOneWidget);
    String total(String c) => tester.widget<Text>(_k('records-total-$c')).data!;
    expect(total('EUR'), '1500 EUR');
    expect(total('CHF'), '2000 CHF');
    expect(find.text('Total of the rows shown'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(1)); // Ada's tick
    await tester.pumpAndSettle();
    expect(find.text('Total of the selection'), findsOneWidget);
    expect(total('EUR'), '1000 EUR');
    expect(_k('records-total-CHF'), findsNothing);
  });

  testWidgets('a partly read table says so and never claims the whole', (
    tester,
  ) async {
    await _pump(tester, const _Host(rows: [_a, _b], complete: false));
    expect(_k('records-partly-read'), findsOneWidget);
    expect(find.textContaining('2 loaded'), findsOneWidget);
  });

  testWidgets('selection is by key: a sort and a new row keep it on the same '
      'record; the bulk action gets exactly those keys', (tester) async {
    Set<String>? exported;
    var rows = <_Rec>[_a, _b];
    late StateSetter set;
    SharedPreferences.setMockInitialValues({});
    await pumpApp(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, s) {
            set = s;
            return _Host(rows: rows, onBulk: (k) => exported = k);
          },
        ),
      ),
      size: const Size(1200, 800),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: _k('records-row-b'), matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
    await tester.tap(_k('records-sort-amount'));
    await tester.pumpAndSettle();
    await tester.tap(_k('records-sort-amount'));
    await tester.pumpAndSettle();
    set(() => rows = [_c, _a, _b]);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Checkbox>(
            find.descendant(
              of: _k('records-row-b'),
              matching: find.byType(Checkbox),
            ),
          )
          .value,
      isTrue,
    );
    await tester.tap(_k('records-bulk-export'));
    expect(exported, {'b'});
  });

  testWidgets('a filter that hides a selected row takes it out of the '
      'selection; a reload without it drops it and says so', (tester) async {
    Set<String>? exported;
    var rows = <_Rec>[_a, _b, _c];
    late StateSetter set;
    await pumpApp(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, s) {
            set = s;
            return _Host(rows: rows, onBulk: (k) => exported = k);
          },
        ),
      ),
      size: const Size(1200, 800),
    );
    await tester.pumpAndSettle();
    await tester.tap(_k('records-select-shown'));
    await tester.pumpAndSettle();
    await tester.enterText(_k('records-filter'), 'a');
    await tester.pumpAndSettle();
    await tester.tap(_k('records-bulk-export'));
    expect(exported, {'a', 'c'});
    set(() => rows = [_a]);
    await tester.pumpAndSettle();
    expect(_k('records-dropped'), findsOneWidget);
    await tester.tap(_k('records-bulk-export'));
    expect(exported, {'a'});
  });

  testWidgets('a reload under a chip: a ticked row the chip now hides leaves '
      'the selection; bar, footer and action agree, and the drop is said', (
    tester,
  ) async {
    Set<String>? exported;
    var rows = <_Rec>[_a, _b, _c];
    late StateSetter set;
    await pumpApp(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, s) {
            set = s;
            return _Host(rows: rows, onBulk: (k) => exported = k);
          },
        ),
      ),
      size: const Size(1200, 800),
    );
    await tester.pumpAndSettle();
    await tester.tap(_k('records-chip-late'));
    await tester.pumpAndSettle();
    await tester.tap(_k('records-select-shown'));
    await tester.pumpAndSettle();
    expect(find.text('Export 2'), findsOneWidget);
    // Ada is paid in the reload: still a row, no longer late.
    set(
      () => rows = [
        (id: 'a', name: 'Ada', cents: 1000, currency: 'EUR', late: false),
        _b,
        _c,
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Export 1'), findsOneWidget);
    expect(
      tester.widget<Text>(_k('records-total-EUR')).data,
      contains('500 EUR'),
    );
    expect(_k('records-dropped'), findsOneWidget);
    await tester.tap(_k('records-bulk-export'));
    expect(exported, {'c'});
  });

  testWidgets('the keyboard: arrows move, Space ticks, Enter opens, Ctrl+A '
      'selects what is shown', (tester) async {
    _Rec? opened;
    await _pump(
      tester,
      _Host(rows: const [_a, _b, _c], onOpen: (r) => opened = r),
    );
    tester.widget<Focus>(_k('records-keys')).focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opened, _b);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
  });

  testWidgets('the secondary click opens the row\'s actions; one that cannot '
      'run says why and does nothing', (tester) async {
    _Rec? reminded;
    await _pump(
      tester,
      _Host(rows: const [_a, _b], onAction: (r) => reminded = r),
    );
    await tester.tap(_k('records-row-a'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(_k('records-action-remind'), findsOneWidget);
    expect(
      tester
          .widget<PopupMenuItem<RowAction>>(_k('records-action-void'))
          .enabled,
      isFalse,
    );
    expect(_k('records-action-void-reason'), findsOneWidget);
    await tester.tap(_k('records-action-remind'));
    await tester.pumpAndSettle();
    expect(reminded, _a);
  });

  testWidgets('the row\'s own ⋯ opens the kit\'s RowMenu, the one every '
      'other way opens; the row stays 36 high', (tester) async {
    _Rec? reminded;
    await connectMouse(tester);
    await _pump(
      tester,
      _Host(rows: const [_a, _b], onAction: (r) => reminded = r),
    );
    final more = find.descendant(
      of: _k('records-row-b'),
      matching: _k('records-action-more'),
    );
    expect(tester.getSize(_k('records-row-b')).height, closeTo(36, 0.5));
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.tap(_k('records-action-remind'));
    await tester.pumpAndSettle();
    expect(reminded, _b);
    final state = tester.state<RowMenuState>(
      find.descendant(of: _k('records-row-a'), matching: find.byType(RowMenu)),
    );
    // The menu's future ends when it closes: opened, not awaited.
    unawaited(state.open());
    await tester.pumpAndSettle();
    expect(_k('records-action-void-reason'), findsOneWidget);
  });

  testWidgets('loading, failed with Try again, and empty with its sentence', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpApp(
      tester,
      const Scaffold(
        body: _Host(rows: [], state: RecordsState.loading),
      ),
      size: const Size(1200, 800),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await _pump(tester, const _Host(rows: [], state: RecordsState.failed));
    expect(_k('records-failed'), findsOneWidget);
    expect(_k('records-retry'), findsOneWidget);
    await _pump(tester, const _Host(rows: []));
    expect(_k('records-empty'), findsOneWidget);
  });

  testWidgets('a row\'s menu says whose actions it holds', (tester) async {
    await _pump(tester, const _Host(rows: [_a, _b]));
    expect(find.byTooltip('More actions for Ada'), findsOneWidget);
    expect(find.byTooltip('More actions for Bruno'), findsOneWidget);
  });

  testWidgets('the first action is always there for a finger', (tester) async {
    _Rec? reminded;
    await _pump(
      tester,
      _Host(rows: const [_a, _b], onAction: (r) => reminded = r),
    );
    expect(find.byTooltip('Remind'), findsNWidgets(2));
    await _settled(tester, tester.tap(find.byTooltip('Remind').last));
    expect(reminded, _b);
  });

  testWidgets('with a mouse the first action comes with the hover', (
    tester,
  ) async {
    final mouse = await connectMouse(tester);
    await _pump(tester, const _Host(rows: [_a, _b]));
    expect(find.byTooltip('Remind'), findsNothing);
    await hoverOver(tester, mouse, _k('records-row-a'));
    expect(find.byTooltip('Remind'), findsOneWidget);
  });

  testWidgets('the filter keeps its name with text in it, and a button '
      'clears it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const _Host(rows: [_a, _b, _c]));
    String name() => tester
        .getSemantics(
          find.descendant(
            of: _k('records-filter'),
            matching: find.byType(EditableText),
          ),
        )
        .label;
    expect(name(), 'Filter');
    expect(_k('records-filter-clear'), findsNothing);
    await _settled(tester, tester.enterText(_k('records-filter'), 'chi'));
    expect(name(), 'Filter');
    expect(_order(tester), ['Chiara']);
    await _settled(tester, tester.tap(find.byTooltip('Clear the text')));
    expect(_order(tester), ['Ada', 'Bruno', 'Chiara']);
    semantics.dispose();
  });

  testWidgets('the footer of a filtered table names the filter, and Show all '
      'takes it away', (tester) async {
    await _pump(tester, const _Host(rows: [_a, _b, _c]));
    expect(find.text('3 shown'), findsOneWidget);
    expect(find.text('Show all'), findsNothing);
    await _settled(tester, tester.enterText(_k('records-filter'), 'ada'));
    expect(find.text('1 of 3 shown · filter: ada'), findsOneWidget);
    await _settled(tester, tester.tap(find.text('Show all')));
    expect(_order(tester), ['Ada', 'Bruno', 'Chiara']);
    expect(find.text('3 shown'), findsOneWidget);

    // A chip hides rows as well: the footer names it, and Show all lifts it.
    await _settled(tester, tester.tap(_k('records-chip-late')));
    expect(find.text('2 of 3 shown · filter: Late'), findsOneWidget);
    await _settled(tester, tester.tap(find.text('Show all')));
    expect(find.text('3 shown'), findsOneWidget);

    // Both names have an a: nothing is hidden, so nothing is offered back.
    await _pump(tester, const _Host(rows: [_a, _c]));
    await _settled(tester, tester.enterText(_k('records-filter'), 'a'));
    expect(find.text('2 shown'), findsOneWidget);
    expect(find.text('Show all'), findsNothing);
  });

  testWidgets('at 390 the same rows are cards', (tester) async {
    await _pump(
      tester,
      const _Host(rows: [_a, _b]),
      size: const Size(390, 800),
    );
    expect(_k('records-card-a'), findsOneWidget);
    expect(find.text('card Ada'), findsOneWidget);
    expect(find.byType(RecordRow<_Rec>), findsNothing);
  });

  testWidgets('#4795 -- too short for its parts (the keyboard up), the table '
      'scrolls as one rather than overflowing', (tester) async {
    await _pump(
      tester,
      const Column(
        children: [
          SizedBox(height: 80, child: _Host(rows: [_a, _b, _c])),
        ],
      ),
      size: const Size(320, 400),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.ancestor(
        of: _k('records-card-a'),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
  });

  testWidgets('rows are 36 with a mouse and 48 once touched', (tester) async {
    await connectMouse(tester);
    await _pump(tester, const _Host(rows: [_a]));
    double height() => tester.getSize(_k('records-row-a')).height;
    expect(height(), lessThan(kMinInteractiveDimension));
    await _settled(tester, tester.tap(_k('records-row-a')));
    expect(height(), greaterThanOrEqualTo(kMinInteractiveDimension));
  });

  testWidgets('#3895: with no mouse connected and no touch yet, a row and '
      'its tick are already a finger\'s 48', (tester) async {
    await _pump(tester, const _Host(rows: [_a]));
    expect(
      tester.getSize(_k('records-row-a')).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    final tick = find.descendant(
      of: _k('records-row-a'),
      matching: find.byType(Checkbox),
    );
    expect(
      tester.getSize(tick.first).shortestSide,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
  });

  // #4097 — a refusal is said as one (told by the error's type and code),
  // a failure as a failure; both keep Try again (#3061).
  testWidgets('the failed row tells a refusal from a failure', (tester) async {
    var retried = 0;
    Future<void> failedWith(Object error) => pumpApp(
      tester,
      RecordsFailed(error: error, onRetry: () => retried++),
    );
    await failedWith(const PostgrestException(message: 'x', code: PgCode.insufficientPrivilege));
    expect(_k('records-denied'), findsOneWidget);
    expect(
      find.text(
        'You do not have access to this. Ask a workspace administrator if '
        'you need it.',
      ),
      findsOneWidget,
    );
    expect(_k('records-failed'), findsNothing);
    await tester.tap(_k('records-retry'));
    expect(retried, 1);

    await failedWith(Exception('the read failed'));
    expect(_k('records-failed'), findsOneWidget);
    expect(_k('records-denied'), findsNothing);
    expect(_k('records-retry'), findsOneWidget);
  });

  for (final height in const [240.0, 300.0, 480.0]) {
    testWidgets('many chips in a table ${height.toInt()} high scroll, and the rows keep their room', (tester) async {
      await _pump(tester, const _Host(rows: [_a, _b, _c], moreChips: 24), size: Size(800, height));
      expect(tester.takeException(), isNull);
      expect(find.text('Ada').hitTestable(), findsOneWidget, reason: 'the first record is on the page');

      await tester.ensureVisible(_k('records-chip-more-23'));
      await tester.pump();
      expect(_k('records-chip-more-23').hitTestable(), findsOneWidget, reason: 'the last chip is reached');
      expect(tester.takeException(), isNull);
    });
  }
}
