// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/features/function_off_notice.dart';
import '../../../../core/theme/app_spacing.dart';

/// What stands beside the switch "Bookable as a whole" of a room, a desk or a floor while it is on and the function that
/// books whole places is switched off: nobody can book the place then. Draws nothing in every other case.
class WholePlaceOffNotice extends ConsumerWidget {
  const WholePlaceOffNotice({super.key, required this.bookable});

  /// Whether the place is marked as bookable as a whole.
  final bool bookable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(functionOffNoticeProvider);
    // nothing is said to be off before the switches of the business are read
    final on = featureOn(ref.watch(enabledFeatureKeysProvider), wholePlaceBookingKey, byDefault: true);
    if (!bookable || on || words == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: words(wholePlaceBookingKey),
    );
  }
}
