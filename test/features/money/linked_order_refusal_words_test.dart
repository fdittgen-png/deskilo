// SPDX-License-Identifier: AGPL-3.0-or-later
// Every reason the server gives for refusing a proposal to a linked business, or the answer to one, has words of its own.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/money/presentation/orders/linked_order_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();
  setUp(registerLinkedOrderRefusals);

  test('each refusal of a proposal has words of its own, and a line is named', () {
    final said = [
      for (final (code, detail) in const [
        (DkCode.dkq22, 'no_link'),
        (DkCode.dkq22, 'copy'),
        (DkCode.dkq22, 'feature'),
        (DkCode.dkq19, 'line_3_price'),
        (DkCode.dkq19, 'currency'),
        (DkCode.dkq19, 'document'),
        (DkCode.dkq20, 'stale'),
        (DkCode.dkq20, 'answered'),
        (DkCode.dkq21, 'service'),
        (DkCode.dkq20, 'not_open'),
        (DkCode.dkq20, 'draft_open'),
        (DkCode.dkq20, 'no_order'),
        (DkCode.dkq19, 'line_2_received'),
        (DkCode.dkq19, 'line_2_billed:F-77'),
      ])
        FeatureRefusals.wordsFor(l10n, code, detail),
    ];
    expect(said, everyElement(isNotNull));
    expect(said.toSet(), hasLength(14));
    expect(said[3], contains('Line 3'));
    expect(said[12], contains('Line 2'));
    expect(said[13], allOf(contains('Line 2'), contains('F-77')), reason: 'the bill is named, so a person knows which');
  });
}
