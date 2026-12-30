// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that asks how a business stands towards VAT shows the note its invoices print. It is the note of today, so it
// changes with the law on the day the law does.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_answer_fields.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  /// The note the form shows an Italian business on the flat rate on [day].
  Future<String> shown(WidgetTester tester, DateTime day) async {
    await pumpApp(
      tester,
      Scaffold(
        body: VatAnswerFields(
          keyPrefix: 'test',
          value: VatRegime.exempt,
          onChanged: (_) {},
          flatRate: '',
          onFlatRate: (_) {},
          country: 'IT',
          reference: ActiveTaxReference.current,
        ),
      ),
      overrides: [clockProvider.overrideWithValue(FixedClock(day)), realClockProvider.overrideWithValue(FixedClock(day))],
    );
    return tester.widget<Text>(find.byKey(const ValueKey('test-legal-text'))).data!;
  }

  testWidgets('the form shows the note of the law in force today', (tester) async {
    expect(await shown(tester, DateTime.utc(2026, 12, 31, 12)), contains('L. 190/2014'));
    await tester.pumpWidget(const SizedBox());
    expect(await shown(tester, DateTime.utc(2027, 1, 1, 12)), contains('artt. 232-243, D.Lgs. 117/2026'));
  });
}
