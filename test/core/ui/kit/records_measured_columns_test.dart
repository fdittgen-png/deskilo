// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A records table measures what it shows. Invariants: an amount, a date and a
// document's number stand whole on one line at every width of a desk and at
// twice the text size, whatever the length of the values loaded and wherever
// in the list the longest stands; the total is on every row at every width;
// new rows measure the columns again and leave the selection, the sort, the
// row the arrows stand on, the place in the list and the typed filter alone;
// and nothing is read again while neither the rows nor the text change.
import 'dart:math' as math;

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/theme/app_spacing.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_fit.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/figures_whole.dart';
import '../../../helpers/pump_app.dart';
import '../../../ux/experience_guards.dart' show loadRealFonts;

typedef _Bill = ({String id, String number, DateTime day, String supplier, String currency, int minor});

/// Twelve amounts between nothing and seven digits, in three currencies.
final List<_Bill> _bills = [
  for (final (i, (currency, minor)) in const [
    ('EUR', 0),
    ('EUR', 185000),
    ('EUR', 222000),
    ('EUR', 123456789),
    ('JPY', 0),
    ('JPY', 980),
    ('JPY', 45000),
    ('JPY', 1234567),
    ('CHF', 5),
    ('CHF', 99999),
    ('CHF', 1050050),
    ('CHF', 123456789),
  ].indexed)
    (
      id: 'b$i',
      number: 'RE-2026-${1000 + i * 37}',
      day: DateTime(2026, 1 + i, 28),
      supplier: i.isEven ? 'Papierhaus am Marktplatz GmbH & Co. KG' : 'Müller',
      currency: currency,
      minor: minor,
    ),
];

_Bill _bill(int i, {String currency = 'EUR', int? minor}) => (
  id: 'b$i',
  number: 'RE-2026-${1000 + i}',
  day: DateTime(2026, 1 + i % 12, 1 + i % 28),
  supplier: 'Supplier $i',
  currency: currency,
  minor: minor ?? 100 + i,
);

Widget _table({List<_Bill>? rows, void Function()? onRead}) => Scaffold(
  body: Builder(
    builder: (context) {
      final format = appFormatOf(context);
      final days = format.dates(DateShape.date);
      return RecordsTable<_Bill>(
        tableId: 'measured',
        rows: rows ?? _bills,
        keyOf: (b) => b.id,
        searchText: (b) => b.supplier,
        onOpen: (_) {},
        cardBuilder: (_, b) => Text(b.supplier),
        bulkActions: [RecordBulkAction(id: 'pay', label: (n) => 'Pay $n', icon: Icons.payments, onRun: (_) {})],
        empty: const Text('none'),
        columns: [
          RecordColumn(
            id: 'date',
            label: 'Date',
            kind: RecordColumnKind.date,
            rank: 3,
            flex: 3,
            cell: (_, b) => Text(days.format(b.day), key: ValueKey('date-${b.id}')),
          ),
          RecordColumn(
            id: 'supplier',
            label: 'Supplier',
            flex: 4,
            hideable: false,
            sortKey: (b) => b.supplier,
            cell: (_, b) => Text(b.supplier, overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(
            id: 'category',
            label: 'Category',
            rank: 4,
            flex: 3,
            sortKey: (b) => b.id,
            cell: (_, b) => const Text('Office supplies and paper'),
          ),
          RecordColumn(
            id: 'number',
            label: 'Number',
            kind: RecordColumnKind.documentNumber,
            rank: 1,
            flex: 3,
            cell: (_, b) => Text(b.number, key: ValueKey('number-${b.id}')),
          ),
          for (final id in const ['net', 'vat', 'total', 'open'])
            RecordColumn(
              id: id,
              label: id,
              kind: RecordColumnKind.number,
              rank: id == 'total' ? 0 : 2,
              flex: 3,
              sortKey: (b) => b.minor,
              cell: (_, b) {
                if (id == 'total') onRead?.call();
                return Text(format.moneyIn(b.currency).formatMinor(b.minor), key: ValueKey('$id-${b.id}'));
              },
            ),
          RecordColumn(
            id: 'note',
            label: 'Note',
            rank: 5,
            flex: 3,
            cell: (_, b) => const Text('Delivered in two parts'),
          ),
        ],
      );
    },
  ),
);

Finder _keyed(String prefix) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));

void main() {
  setUpAll(loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in const [840.0, 1024.0, 1280.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'twelve amounts of three currencies at $width px and ${scale}x text: each stands on one line and none is cut',
        (tester) async {
          await pumpApp(tester, _table(), size: Size(width, 1600), textScale: scale);
          await tester.pumpAndSettle();
          expect(_keyed('total-'), findsNWidgets(_bills.length), reason: 'the total is on every row');
          for (final id in const ['net-', 'vat-', 'total-', 'open-', 'date-', 'number-']) {
            expect(figureProblems(tester, _keyed(id)), isEmpty);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('the total is on every row and whole at every width a table is drawn in, words before it give way', (
    tester,
  ) async {
    for (var width = 600.0; width <= 1280; width += 40) {
      await pumpApp(tester, _table(), size: Size(width, 1600));
      await tester.pumpAndSettle();
      expect(_keyed('total-'), findsNWidgets(_bills.length), reason: '$width px');
      expect(figureProblems(tester, _keyed('total-')), isEmpty, reason: '$width px');
      expect(find.textContaining('Papierhaus'), findsWidgets, reason: 'who it is from, at $width px');
      expect(tester.takeException(), isNull, reason: '$width px');
    }
  });

  testWidgets('the longest value counts wherever it stands: no column moves when the rows scroll to it', (
    tester,
  ) async {
    final rows = [for (var i = 0; i < 300; i++) _bill(i), _bill(300, currency: 'CHF', minor: 123456789)];
    await pumpApp(tester, _table(rows: rows), size: const Size(1024, 700));
    await tester.pumpAndSettle();
    final edge = tester.getRect(_keyed('total-').first).right;
    await tester.drag(find.byKey(const ValueKey('records-rows')), const Offset(0, -40000));
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('total-b300'));
    expect(last, findsOneWidget);
    expect(figureProblems(tester, last), isEmpty);
    expect(tester.getRect(last).right, closeTo(edge, 0.01));
  });

  testWidgets('new rows with a longer amount measure the column again and move nothing else', (tester) async {
    var rows = [for (var i = 0; i < 200; i++) _bill(i)];
    late StateSetter set;
    await pumpApp(
      tester,
      StatefulBuilder(
        builder: (context, s) {
          set = s;
          return _table(rows: rows);
        },
      ),
      size: const Size(1024, 700),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('records-sort-total')));
    await tester.enterText(find.byKey(const ValueKey('records-filter')), 'supplier');
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('records-rows')), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final row = find.byWidgetPredicate((w) => w is RecordRow<_Bill>).hitTestable().at(3);
    final id = tester.widget<RecordRow<_Bill>>(row).row.id;
    await tester.tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    await tester.tap(find.byKey(ValueKey('total-$id')));
    await tester.pumpAndSettle();
    final at = tester.getRect(find.byKey(ValueKey('records-row-$id')));

    set(() => rows = [...rows, _bill(200, currency: 'CHF', minor: 123456789)]);
    await tester.pumpAndSettle();
    final shown = tester.widget<RecordRow<_Bill>>(find.byKey(ValueKey('records-row-$id')));
    expect(shown.selected, isTrue, reason: 'the selection stays');
    expect(shown.focused, isTrue, reason: 'the row the arrows stand on stays');
    expect(tester.getRect(find.byKey(ValueKey('records-row-$id'))), at, reason: 'the place in the list stays');
    expect(
      tester.widget<TextField>(find.byKey(const ValueKey('records-filter'), skipOffstage: false)).controller!.text,
      'supplier',
    );
    await tester.drag(find.byKey(const ValueKey('records-rows')), const Offset(0, -40000));
    await tester.pumpAndSettle();
    expect(
      figureProblems(tester, find.byKey(const ValueKey('total-b200'))),
      isEmpty,
      reason: 'sorted by its total, the last',
    );
  });

  testWidgets('a tick, a sort or a scroll reads no amount again but those it draws', (tester) async {
    var read = 0;
    await pumpApp(
      tester,
      _table(rows: [for (var i = 0; i < 5000; i++) _bill(i)], onRead: () => read++),
      size: const Size(1280, 700),
    );
    await tester.pumpAndSettle();
    read = 0;
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('records-sort-supplier')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('records-rows')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(read, lessThan(500), reason: 'the rows drawn, not the 5000 loaded');
  });

  for (final locale in const ['en', 'de', 'fr', 'it']) {
    testWidgets('$locale: every amount fits the width that was measured from its shape', (tester) async {
      final random = math.Random(5831);
      final amounts = [
        for (var i = 0; i < 1500; i++)
          _bill(
            i,
            currency: const ['EUR', 'JPY', 'CHF'][i % 3],
            minor: random.nextInt(math.pow(10, 3 + i % 7).toInt()),
          ),
      ];
      final ruler = RecordRuler<_Bill>();
      for (final scale in const [1.0, 1.3, 2.0]) {
        late BuildContext context;
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox.shrink();
              },
            ),
          ),
          locale: Locale(locale),
          textScale: scale,
        );
        String written(_Bill b) => appFormatOf(context).moneyIn(b.currency).formatMinor(b.minor);
        final fit = ruler.fit(
          context,
          columns: [
            RecordColumn(
              id: 'who',
              label: 'Who',
              hideable: false,
              cell: (_, _) => Text('Papierhaus am Marktplatz ' * 3),
            ),
            RecordColumn(id: 'total', label: 'Total', kind: RecordColumnKind.number, cell: (_, b) => Text(written(b))),
          ],
          rows: amounts,
          width: 900,
        );
        final room = fit.widths.last - 2 * AppSpacing.sm;
        final style = Theme.of(context).textTheme.bodyMedium!.merge(recordFigures(RecordColumnKind.number));
        for (final b in amounts) {
          final painter = TextPainter(
            text: TextSpan(text: written(b), style: style),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(scale),
          )..layout();
          expect(painter.width, lessThanOrEqualTo(room), reason: '${written(b)} at ${scale}x');
          painter.dispose();
        }
      }
    });
  }
}
