// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the workspace feature asks about a country and the money feature knows: the coverage cells beside a country choice, and
// the usual VAT rates a new business starts with. Composed here, where both features are, so workspace imports nothing of money.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/presentation/widgets/country_coverage_notice.dart';
import '../features/money/presentation/widgets/usual_vat_rates.dart';
import '../features/workspace/providers/country_choice_notice.dart';
import '../features/workspace/providers/usual_vat_rates.dart';

/// Puts the coverage notice of a country choice in a scope's overrides (main.dart, the demo container, the test
/// helpers).
final Override countryChoiceNoticeFromMoney = countryChoiceNoticeProvider.overrideWithValue(
  (country) => CountryCoverageNotices(country: country, operations: setupCoverageOperations),
);

/// Puts the usual VAT rates of a country in a scope's overrides, in the same places.
final Override usualVatRatesFromMoney = usualVatRatesProvider.overrideWithValue(usualVatRatesOf);
