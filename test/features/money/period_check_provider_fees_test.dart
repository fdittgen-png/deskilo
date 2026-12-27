// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of payment providers in the check of a period: an amount that is not in the books is a difference, what somebody
// has to choose or to ask stands apart and is neither counted nor called right, and a line leads to the choice.
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'period_check_answers.dart';

/// One line about fees, for [reason].
Map<String, Object?> _fee(String reason, {String? provider = 'stripe', String currency = 'EUR', int cents = 1500}) => {
  'reason': reason,
  'provider': ?provider,
  'currency': currency,
  'amount_cents': cents,
  'documents': 3,
};

/// The answer whose payments with providers are clean and list [fees] beside them.
PeriodCheck _check(List<Map<String, Object?>> fees) =>
    PeriodCheck.fromJson(periodAnswer(provider: cleanPart({'fees': fees})));

void main() {
  test('fees in another currency are a difference: they are not in the books', () {
    final check = _check([_fee('fee_other_currency', currency: 'USD')]);
    expect(check.verdict, PeriodCheckVerdict.differences);
    final line = check.section(PeriodCheckPart.provider).differences.single;
    expect((line.reason, line.currency, line.amountCents), (PeriodCheckReason.feeOtherCurrency, 'USD', 1500));
  });

  test('a missing choice and a question for the accountant leave the check clean and stand apart', () {
    final check = _check([_fee('fee_kind_missing'), _fee('fee_vat_to_check', provider: null)]);
    expect(check.verdict, PeriodCheckVerdict.clean);
    final part = check.section(PeriodCheckPart.provider);
    expect(part.differences, isEmpty);
    expect(part.known, isEmpty);
    expect(part.toClear.map((f) => f.reason), [PeriodCheckReason.feeKindMissing, PeriodCheckReason.feeVatToCheck]);
  });

  test('a reason this build does not know is not checked, never clean', () {
    expect(_check([_fee('fee_of_tomorrow')]).verdict, PeriodCheckVerdict.notChecked);
  });

  testWidgets('the page names provider and amount, says whom to ask, and leads to the choice', (tester) async {
    final opened = <String>[];
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: PeriodCheckResult(
            check: _check([
              _fee('fee_other_currency', currency: 'USD', cents: 700),
              _fee('fee_kind_missing'),
              _fee('fee_vat_to_check', provider: null, cents: 900),
            ]),
            onOpen: opened.add,
          ),
        ),
      ),
      size: const Size(390, 2400),
      locale: const Locale('en'),
    );
    expect(find.byKey(const ValueKey('period-check-to-clear-provider')), findsOneWidget);
    expect(find.textContaining(r'kept $7.00 in fees'), findsOneWidget);
    expect(find.textContaining('€9.00. To be checked with your accountant.'), findsOneWidget);
    await tester.tap(find.textContaining('how its fees are taxed is not chosen yet'));
    expect(opened, ['/money/accounting/chart?step=fees']);
  });
}
