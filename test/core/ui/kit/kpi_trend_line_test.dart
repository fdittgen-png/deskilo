// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A figure tile's small line: drawn only from enough known points, with
// fewer the tile shows its figure and its comparison alone; never said to a
// screen reader, which hears the figure and its change; at a phone's and a
// desk's width.
import 'package:deskilo/core/ui/kit/dashboard_grid.dart';
import 'package:deskilo/core/ui/kit/kpi_trend_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump_app.dart';

const _line = ValueKey('kpi-trend-line');

/// [n] known points, rising.
List<num?> _points(int n) => [for (var i = 0; i < n; i++) 100 + i * 10];

Future<void> _pumpTiles(
  WidgetTester tester,
  double width,
  Map<String, List<num?>> tiles,
) async {
  await pumpApp(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        child: DashboardGrid(
          minTileWidth: kpiTileMinWidth,
          children: [
            for (final MapEntry(:key, :value) in tiles.entries)
              KpiTile(
                key: ValueKey(key),
                label: 'Invoiced',
                figure: '€1,200.00',
                note: 'This month',
                trend: KpiTrendDirection.up,
                trendChange: '+€150.00 vs previous',
                trendPoints: value,
              ),
          ],
        ),
      ),
    ),
    size: Size(width, 900),
  );
  await tester.pumpAndSettle();
}

Finder _lineOf(String key) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.byKey(_line));

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width the line shows from the minimum of known points, '
        'and with fewer the tile keeps its figure and comparison alone', (
      tester,
    ) async {
      await _pumpTiles(tester, width, {
        'enough': _points(kpiTrendLineMinPoints),
        'short': _points(kpiTrendLineMinPoints - 1),
        'gappy': [
          ..._points(kpiTrendLineMinPoints - 1),
          null,
          null,
        ],
        'none': const [],
      });
      expect(_lineOf('enough'), findsOneWidget);
      for (final key in ['short', 'gappy', 'none']) {
        expect(_lineOf(key), findsNothing, reason: '$key has too few points');
        expect(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.text('€1,200.00'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(KpiTrendMark),
          ),
          findsOneWidget,
        );
      }
      final line = tester.getSize(_lineOf('enough'));
      expect(line.width, greaterThan(0));
      expect(line.width, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width the line is decorative: a screen reader hears '
        'the figure and its change, never the line', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpTiles(tester, width, {
        'with': _points(kpiTrendLineMinPoints + 3),
        'without': const [],
      });
      expect(_lineOf('with'), findsOneWidget);
      expect(
        tester.widget<ExcludeSemantics>(_lineOf('with')).excluding,
        isTrue,
      );
      // The figure and its change are said on both tiles, the line on none.
      expect(find.bySemanticsLabel(RegExp('€1,200.00')), findsNWidgets(2));
      expect(
        find.bySemanticsLabel(RegExp(r'\+€150\.00 vs previous')),
        findsNWidgets(2),
      );
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }

  test('the minimum is more than the two points a comparison already words',
      () {
    expect(kpiTrendLineMinPoints, greaterThan(2));
  });
}
