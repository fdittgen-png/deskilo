// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4652 -- a VAT rate's percent is filled in as the reader writes it, and read back by the field's parser.
import 'package:deskilo/core/format/decimal_input.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_rate_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (locale, reduced, whole) in const [
    ('en', '5.5', '20'),
    ('fr', '5,5', '20'),
    ('de', '5,5', '20'),
    ('es', '5,5', '20'),
    ('it', '5,5', '20'),
  ]) {
    test('in $locale a reduced rate reads $reduced and a whole one $whole', () {
      expect(vatPercentText(5.5, locale: locale), reduced);
      expect(vatPercentText(20, locale: locale), whole);
      expect(
        parseDecimalInput(
          vatPercentText(5.5, locale: locale),
          grouping: false,
        )?.toDouble(),
        5.5,
      );
    });
  }
}
