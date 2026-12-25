// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a setup step that belongs to another feature, in words: its prices, its VAT, its approvals. The
// setup guide names the seam; the app fills it from the features that own the values
// (lib/app/setup_step_values_wiring.dart), so this feature imports none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/setup_step_id.dart';

/// Says the value of a step of a business in the person's words, given its currency and the wire value of its VAT
/// regime: null while it is read, when it cannot be read, and when there is none. No step has one until the app gives it.
final setupStepValueReadsProvider =
    Provider<
      Map<
        SetupStepId,
        String? Function(BuildContext context, WidgetRef ref, ({String currencyCode, String vatRegime}) business)
      >
    >((ref) => const {});
