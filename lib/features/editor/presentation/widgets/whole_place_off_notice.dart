// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/presentation/widgets/switched_off_notice.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// What stands beside the switch "Bookable as a whole" of a room, a desk or a floor while it is on and the function that
/// books whole places is switched off: nobody can book the place then. Draws nothing in every other case.
class WholePlaceOffNotice extends ConsumerWidget {
  const WholePlaceOffNotice({super.key, required this.bookable});

  /// Whether the place is marked as bookable as a whole.
  final bool bookable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!bookable || ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.levelBooking)) {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.sm),
      child: SwitchedOffNotice(feature: WorkspaceFeature.levelBooking),
    );
  }
}
