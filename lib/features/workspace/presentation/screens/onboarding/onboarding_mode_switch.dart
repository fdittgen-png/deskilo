// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The onboarding's Create / Join switch; stacked under a large text scale. #4746 -- apart from the screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';

class OnboardingModeSwitch extends StatelessWidget {
  const OnboardingModeSwitch({super.key, required this.join, required this.onChanged});

  /// True: Join is selected.
  final bool join;

  /// Null while busy: the switch is disabled.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final changed = onChanged;
    return SegmentedButton<bool>(
      direction: MediaQuery.textScalerOf(context).scale(1) > 1.3 ? Axis.vertical : Axis.horizontal,
      segments: [
        ButtonSegment(value: false, label: Text(l10n.onboardingCreateTab)),
        ButtonSegment(value: true, label: Text(l10n.onboardingJoinTab)),
      ],
      selected: {join},
      onSelectionChanged: changed == null ? null : (selection) => changed(selection.first),
    );
  }
}
