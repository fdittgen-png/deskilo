// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a screen reader hears of the month's figures at the top of the invoicing home: one sentence for each figure, its
// amounts with it, in the strip of a small window and in the card of the desk alike.
import 'package:deskilo/core/ui/kit/owed_card.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_list.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_summary_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const List<OwedFigure> _figures = [
  (label: 'Invoiced in December', values: ['€480.00']),
  (label: 'Received in December', values: ['€120.00', 'CHF 35.00']),
];

/// The two places that say the month's figures.
final _places = <String, Widget>{
  'the strip': InvoicingSummaryStrip(
    owed: const [],
    toDo: 0,
    filter: InvoicingFilter.open,
    onFilter: (_) {},
    toDoCard: const SizedBox.shrink(),
    monthFigures: _figures,
  ),
  'the card': const OwedCard(label: 'Owed', blocks: [], figures: _figures),
};

void main() {
  for (final MapEntry(key: name, value: place) in _places.entries) {
    testWidgets('$name: each figure of the month is heard as one sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: place)));
      await tester.pumpAndSettle();
      final heard = [
        for (final node in find.semantics.byLabel(RegExp('December|€|CHF')).evaluate()) node.label,
      ];
      expect(heard, ['Invoiced in December: €480.00', 'Received in December: €120.00, CHF 35.00']);
      semantics.dispose();
    });
  }
}
