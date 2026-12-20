// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The country coverage cells beside a country choice: the workspace feature asks for a notice, the money feature,
// which owns the coverage, draws it. Composed here, where both features are, so workspace imports nothing of money.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/presentation/widgets/country_coverage_notice.dart';
import '../features/workspace/providers/country_choice_notice.dart';

/// Puts the coverage notice of a country choice in a scope's overrides (main.dart, the demo container, the test
/// helpers).
final Override countryChoiceNoticeFromMoney = countryChoiceNoticeProvider.overrideWithValue(
  (country) => CountryCoverageNotices(country: country, operations: setupCoverageOperations),
);
