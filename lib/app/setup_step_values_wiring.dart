// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup guide says under a step and another feature knows: the prices and the VAT from money, the approvals
// from events. Composed here, where all three are, so workspace imports neither.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/events/presentation/setup_approvals_value.dart';
import '../features/money/presentation/setup_money_values.dart';
import '../features/workspace/domain/setup_step_id.dart';
import '../features/workspace/providers/setup_step_value_reads.dart';

/// Puts the readings of those steps in a scope's overrides (main.dart, the demo container, the test helpers).
final Override setupStepValuesFromFeatures = setupStepValueReadsProvider.overrideWithValue({
  SetupStepId.pricing: setupPricingValue,
  SetupStepId.vat: setupVatValue,
  SetupStepId.approvals: (context, ref, _) => setupApprovalsValue(context, ref),
});
