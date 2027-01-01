// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which filters a records table offers. Invariants: a filter with nothing
// behind it is not there, unless it is chosen; typing takes none away; one
// whose records are not all read, or not counted, stays; none goes while the
// pointer or the focus is among the filters, and it goes when they leave;
// without any filter there is no empty line; and the line that says what is
// filtered ends with what is filtered.
import 'package:deskilo/core/storage/prefs_stores.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_toolbar.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/pump_app.dart';

typedef _Bill = ({String id, bool late, bool paid});

const _Bill _late = (id: 'late', late: true, paid: false);
const _Bill _paid = (id: 'paid', late: false, paid: true);

Finder _k(String key) => find.byKey(ValueKey(key));
final _isLate = _k('records-chip-late');
final _isPaid = _k('records-chip-paid');

/// The bills shown, as a page that reads them again shows others.
final _bills = ValueNotifier<List<_Bill>>(const []);

Future<void> _pump(
  WidgetTester tester,
  List<_Bill> bills, {
  Size size = const Size(1200, 800),
  bool counted = true,
  String? chip,
  int? paidOfServer,
}) async {
  SharedPreferences.setMockInitialValues({});
  _bills.value = bills;
  await pumpApp(
    tester,
    Scaffold(
      body: ValueListenableBuilder(
        valueListenable: _bills,
        builder: (context, rows, _) => RecordsTable<_Bill>(
          tableId: 'filters',
          columnStore: const PrefsStringStore('records_columns_filters'),
          rows: rows,
          counted: counted,
          keyOf: (b) => b.id,
          searchText: (b) => b.id,
          initialQuery: RecordsQuery(chip: chip),
          onOpen: (_) {},
          cardBuilder: (_, b) => Text('card ${b.id}'),
          empty: const Text('none'),
          columns: [RecordColumn(id: 'id', label: 'Bill', hideable: false, cell: (_, b) => Text('bill ${b.id}'))],
          chips: [
            RecordChip(id: 'late', label: 'Late', keeps: (b) => b.late),
            RecordChip(id: 'paid', label: 'Paid', keeps: (b) => b.paid, total: paidOfServer),
          ],
        ),
      ),
    ),
    size: size,
  );
  await tester.pumpAndSettle();
}

Future<void> _read(WidgetTester tester, List<_Bill> bills) async {
  _bills.value = bills;
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('on a phone the filter stands at the start of the list, with one filter behind it or with none', (tester) async {
    for (final bills in const [[_late], <_Bill>[(id: 'plain', late: false, paid: false)]]) {
      await _pump(tester, bills, size: const Size(390, 844));
      expect(tester.getTopLeft(find.byType(TextField)).dx, lessThan(32), reason: '$bills');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a filter with nothing behind it is not offered, and comes when there is something', (tester) async {
    await _pump(tester, const [_paid]);
    expect(_isPaid, findsOneWidget);
    expect(_isLate, findsNothing);
    await _read(tester, const [_paid, _late]);
    expect(_isLate, findsOneWidget);
  });

  testWidgets('the one that is chosen stays, with its 0, until it is taken off', (tester) async {
    await _pump(tester, const [_paid], chip: 'late');
    expect(find.text('Late 0'), findsOneWidget);
    await tester.tap(_isLate);
    await tester.pumpAndSettle();
    expect(_isLate, findsNothing);
  });

  testWidgets('typing takes no filter away', (tester) async {
    await _pump(tester, const [_paid, _late]);
    await tester.enterText(_k('records-filter'), 'late');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Paid 0'), findsOneWidget);
  });

  testWidgets('a list that is not counted, and a count of the server, decide for themselves', (tester) async {
    await _pump(tester, const [_late], counted: false);
    expect(_isPaid, findsOneWidget, reason: 'nobody knows yet whether there is one');
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, const [_late], paidOfServer: 3);
    expect(find.text('Paid 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, const [_late, _paid], paidOfServer: 0);
    expect(_isPaid, findsNothing);
  });

  testWidgets('a list read in part offers a filter that finds none so far', (tester) async {
    final controller = RecordsController<_Bill>(
      query: const RecordsQuery(),
      keyOf: (b) => b.id,
      searchText: (b) => b.id,
      chips: [RecordChip(id: 'paid', label: 'Paid', keeps: (b) => b.paid)],
      columns: const [],
    )..rowsChanged(const [_late], chips: [RecordChip(id: 'paid', label: 'Paid', keeps: (b) => b.paid)], columns: const []);
    addTearDown(controller.dispose);
    final text = TextEditingController();
    addTearDown(text.dispose);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    for (final complete in [false, true]) {
      await pumpApp(
        tester,
        Scaffold(
          body: RecordsToolbar<_Bill>(
            controller: controller,
            filter: (text: text, focus: focus),
            columns: const [],
            onToggleColumn: (_) {},
            compact: false,
            complete: complete,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_isPaid, complete ? findsNothing : findsOneWidget, reason: 'complete: $complete');
    }
  });

  testWidgets('none goes under the pointer; it goes when the pointer leaves', (tester) async {
    await _pump(tester, const [_paid, _late]);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(_isLate));
    await tester.pumpAndSettle();
    await _read(tester, const [_paid]);
    expect(find.text('Late 0'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.text('bill paid')));
    await tester.pumpAndSettle();
    expect(_isLate, findsNothing);
  });

  testWidgets('nor under the focus of the keyboard', (tester) async {
    await _pump(tester, const [_paid, _late]);
    Focus.of(tester.element(find.text('Late 1'))).requestFocus();
    await tester.pumpAndSettle();
    await _read(tester, const [_paid]);
    expect(find.text('Late 0'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(_isLate, findsNothing);
  });

  testWidgets('on a phone a list without any filter to offer has no empty line', (tester) async {
    await _pump(tester, const [(id: 'new', late: false, paid: false)], size: const Size(390, 800));
    expect(find.text('card new'), findsOneWidget);
    expect(_k('records-chips'), findsNothing);
  });

  test('the line of what is filtered ends with what is filtered', () {
    for (final locale in AppLocalizations.supportedLocales) {
      expect(lookupAppLocalizations(locale).recordsShownFiltered(1, 3, 'Late'), endsWith('Late'), reason: '$locale');
    }
  });
}
