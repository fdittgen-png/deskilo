// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The footer of a records table adds up more than one thing: beside the total
// stands the sum of a column that has one, under that column's name, each
// currency for itself. A list that is not counted states neither. What
// remains to pay of the invoices is added as their own rows show it.
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_footer.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_remaining_column.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/demo_money.dart';
import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Widget _footer(List<RecordSum> sums, {bool counted = true}) => Scaffold(
  body: RecordsFooter(
    shown: 3,
    loaded: 3,
    complete: true,
    counted: counted,
    totals: const {'EUR': 33200, 'CHF': 16600},
    sums: sums,
    scope: TotalScope.shown,
    format: (c, m) => '$c ${m / 100}',
  ),
);

const _remaining = (id: 'remaining', label: 'Remaining to pay', totals: {'EUR': 10000, 'CHF': 500});

void main() {
  testWidgets('beside the total stands the sum of a column under its name, per currency', (tester) async {
    await pumpApp(tester, _footer(const [_remaining]), size: const Size(1200, 400));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_k('records-total-EUR')).data, 'EUR 332.0');
    final name = find.text('Remaining to pay');
    expect(name, findsOneWidget);
    expect(tester.widget<Text>(_k('records-sum-remaining-EUR')).data, 'EUR 100.0');
    expect(tester.widget<Text>(_k('records-sum-remaining-CHF')).data, 'CHF 5.0');
    expect(tester.getTopLeft(name).dx, greaterThan(tester.getTopRight(_k('records-total-EUR')).dx));
    expect(tester.getTopRight(name).dx, lessThan(tester.getTopLeft(_k('records-sum-remaining-CHF')).dx));
  });

  testWidgets('a column with nothing to add has no name there, and a list that is not counted no sum', (tester) async {
    await pumpApp(tester, _footer(const [(id: 'remaining', label: 'Remaining to pay', totals: {})]));
    await tester.pumpAndSettle();
    expect(find.text('Remaining to pay'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, _footer(const [_remaining], counted: false));
    await tester.pumpAndSettle();
    expect(find.text('Remaining to pay'), findsNothing);
    expect(_k('records-total-EUR'), findsNothing);
  });

  testWidgets('what remains of the invoices is added as their rows show it: a payment and a credit note counted once, '
      'francs never with euros', (tester) async {
    final money = DemoMoney();
    for (final member in ['member-1', 'member-2', 'member-3']) {
      await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: member, period: kTestPeriod);
    }
    final part = money.invoices[0];
    money.invoices[1] = money.invoices[1].copyWith(currency: 'CHF');
    final credited = money.invoices[2];
    final note = credited.copyWith(
      id: 'note',
      number: 'AV-1',
      creditOfInvoiceId: credited.id,
      lines: const [],
      totalCents: -credited.totalCents,
    );
    final all = [...money.invoices, note];
    final matches = {
      part.id: InvoiceMatch(
        invoiceId: part.id,
        paidCents: 6600,
        resolution: MatchResolution.underAccepted.wire,
        matchedAt: kTestNow,
      ),
    };
    late RecordColumn<Invoice> column;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          column = invoiceRemainingColumn(context, all: all, matches: matches);
          return Column(children: [for (final i in all) column.cell(context, i)]);
        },
      ),
    );
    await tester.pumpAndSettle();
    final shown = {
      for (final i in all) i.id: tester.widget<Text>(_k('invoice-remaining-${i.id}')).data,
    };
    expect(shown.values, ['€100.00', 'CHF\u00a0166.00', '€0.00', '€0.00'], reason: '$shown');
    expect(totalsByCurrency(all, column.sumOf!), {'EUR': 10000, 'CHF': 16600});
  });
}
