// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which columns a records table draws and how wide each is. Invariants: a
// column whose values are read whole has the width of its longest value or
// is not there at all; words give way first, down to their least width; then
// columns go, the highest rank first, and one that may not be hidden stays;
// the widths add up to the table's, whatever it is. The decisions are pure; a
// table at a narrow width then shows each heading whole.
import 'package:deskilo/core/ui/adaptive/window_class.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/pump_app.dart';

RecordColumn<String> _c(
  String id, {
  int flex = 1,
  bool hideable = true,
  WindowClass shownFrom = WindowClass.compact,
  RecordColumnKind kind = RecordColumnKind.text,
  int? rank,
}) => RecordColumn(
  id: id,
  label: id,
  flex: flex,
  hideable: hideable,
  kind: kind,
  rank: rank,
  shownFrom: shownFrom,
  cell: (_, r) => Text(r),
);

/// What a column of words needs, and what a value read whole needs.
RecordWidth _words(double floor, double least, double whole) => (floor: floor, least: least, whole: whole);
RecordWidth _whole(double width) => (floor: width, least: width, whole: width);

double _sum(List<double> widths) => widths.fold(0, (a, b) => a + b);

List<String> _ids(List<RecordColumn<String>> columns) => [
  for (final c in columns) c.id,
];

void main() {
  group('the columns that fit', () {
    final columns = [
      _c('name', hideable: false),
      _c('note', shownFrom: WindowClass.large),
      _c('amount'),
      _c('date', shownFrom: WindowClass.expanded),
    ];
    const mins = {'name': 100.0, 'note': 100.0, 'amount': 100.0, 'date': 100.0};

    test('all of them when their words fit', () {
      expect(_ids(columnsFitting(columns, mins, 400)), [
        'name',
        'note',
        'amount',
        'date',
      ]);
    });

    test('the least needed goes first: the one a wider window shows later, '
        'then the right-most', () {
      expect(_ids(columnsFitting(columns, mins, 350)), [
        'name',
        'amount',
        'date',
      ]);
      expect(_ids(columnsFitting(columns, mins, 250)), ['name', 'amount']);
    });

    test('a column that may not be hidden is never dropped', () {
      expect(_ids(columnsFitting(columns, mins, 10)), ['name']);
    });
  });

  group('the rank', () {
    test('the highest goes first, whatever the place; zero never goes', () {
      final columns = [
        _c('number', rank: 0),
        _c('supplier', hideable: false),
        _c('category', rank: 3),
        _c('state', rank: 1),
        _c('total', rank: 0),
        _c('receipt', rank: 2),
      ];
      final each = {for (final c in columns) c.id: 100.0};
      expect(_ids(columnsFitting(columns, each, 500)), ['number', 'supplier', 'state', 'total', 'receipt']);
      expect(_ids(columnsFitting(columns, each, 400)), ['number', 'supplier', 'state', 'total']);
      expect(_ids(columnsFitting(columns, each, 300)), ['number', 'supplier', 'total']);
      expect(_ids(columnsFitting(columns, each, 100)), ['number', 'supplier', 'total']);
    });

    test('a list that ranks nothing loses its words and its dates before its figures and its state', () {
      final columns = [
        _c('who', hideable: false),
        _c('state', kind: RecordColumnKind.state),
        _c('note'),
        _c('total', kind: RecordColumnKind.number),
        _c('day', kind: RecordColumnKind.date),
      ];
      final each = {for (final c in columns) c.id: 100.0};
      expect(_ids(columnsFitting(columns, each, 400)), ['who', 'state', 'note', 'total']);
      expect(_ids(columnsFitting(columns, each, 300)), ['who', 'state', 'total']);
    });

    test('a column that cannot be read stays while it has no rank, and goes by the one it is given', () {
      List<RecordColumn<String>> ranked(int? rank) =>
          [_c('who', hideable: false), _c('total', kind: RecordColumnKind.number), _c('acts', rank: rank)];
      const each = {'who': 100.0, 'total': 100.0, 'acts': 100.0};
      expect(_ids(columnsFitting(ranked(null), each, 200, unread: {'acts'})), ['who', 'acts']);
      expect(_ids(columnsFitting(ranked(2), each, 200, unread: {'acts'})), ['who', 'total']);
    });
  });

  group('the widths', () {
    final columns = [_c('a', flex: 3), _c('b'), _c('c')];

    test('with room for everything the columns share it by flex', () {
      final widths = recordColumnWidths(columns, {'a': _words(20, 40, 50), 'b': _whole(50), 'c': _whole(50)}, 500);
      expect(widths, [300, 100, 100]);
    });

    test('a share under what a column needs whole is raised to it, the others '
        'share the rest, the sum kept', () {
      final widths = recordColumnWidths(columns, {'a': _words(20, 40, 50), 'b': _whole(120), 'c': _whole(50)}, 300);
      expect(widths[1], 120);
      expect(widths[0], greaterThanOrEqualTo(50));
      expect(widths[2], greaterThanOrEqualTo(50));
      expect(_sum(widths), closeTo(300, 0.01));
    });

    test('with less room a figure keeps its width and the words give way, '
        'each by the same part of what it lacks', () {
      final widths = recordColumnWidths(columns, {'a': _words(60, 100, 300), 'b': _whole(120), 'c': _words(60, 100, 200)}, 470);
      expect(widths[1], 120);
      expect(widths[0], closeTo(200, 0.01), reason: 'half of the 200 it lacks');
      expect(widths[2], closeTo(150, 0.01), reason: 'half of the 100 it lacks');
      expect(_sum(widths), closeTo(470, 0.01));
    });

    test('where nothing more may go, words shrink to the word of their heading before a figure loses anything', () {
      final widths = recordColumnWidths(columns, {'a': _words(60, 100, 300), 'b': _whole(120), 'c': _words(60, 100, 200)}, 280);
      expect(widths[1], 120);
      expect(widths[0], closeTo(80, 0.01));
      expect(widths[2], closeTo(80, 0.01));
    });

    test('in a room too small for all of it the row still ends where the table ends', () {
      final widths = recordColumnWidths(columns, {'a': _words(60, 100, 300), 'b': _whole(120), 'c': _words(60, 100, 200)}, 120);
      expect(_sum(widths), closeTo(120, 0.01));
    });
  });

  testWidgets('at a narrow width a heading is whole and the least needed '
      'column gives way', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(640, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final columns = [
      RecordColumn<String>(
        id: 'name',
        label: 'Name',
        hideable: false,
        flex: 3,
        cell: (_, r) => Text(r),
      ),
      RecordColumn<String>(
        id: 'category',
        label: 'Category',
        sortKey: (r) => r,
        cell: (_, r) => Text(r),
      ),
      RecordColumn<String>(
        id: 'format',
        label: 'Format',
        shownFrom: WindowClass.large,
        sortKey: (r) => r,
        cell: (_, r) => Text(r),
      ),
      RecordColumn<String>(
        id: 'amount',
        label: 'Amount',
        kind: RecordColumnKind.number,
        sortKey: (r) => r,
        cell: (_, r) => Text(r),
      ),
    ];
    await pumpApp(
      tester,
      Scaffold(
        body: RecordsTable<String>(
          tableId: 'fit-test',
          rows: const ['one', 'two'],
          keyOf: (r) => r,
          columns: columns,
          searchText: (r) => r,
          onOpen: (_) {},
          cardBuilder: (_, r) => Text(r),
          empty: const Text('none'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final id in ['category', 'amount']) {
      final heading = find.descendant(
        of: find.byKey(ValueKey('records-sort-$id')),
        matching: find.byType(Text),
      );
      final box = tester.renderObject<RenderParagraph>(heading.first);
      final lines = box.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: box.text.toPlainText().length),
      );
      expect({for (final b in lines) b.top.round()}, hasLength(1), reason: id);
    }
    expect(find.byKey(const ValueKey('records-sort-format')), findsNothing);
  });
}
