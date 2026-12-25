// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a cost the business pays regularly ends: when somebody ends it, after a number of times, or on a day. The count and
// the day are asked only once they are chosen.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';

/// The ways a recurring cost ends.
enum ScheduleEnding {
  /// It goes on until somebody ends it.
  never,

  /// After a counted number of periods.
  times,

  /// On a last day.
  day,
}

/// The choice of the end.
class ScheduleEndsChoice extends StatelessWidget {
  const ScheduleEndsChoice({required this.value, required this.onChanged, super.key});

  final ScheduleEnding value;
  final ValueChanged<ScheduleEnding> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDropdownField<ScheduleEnding>(
      key: const ValueKey('schedule-ending'),
      value: value,
      label: l10n.recurringCostEndsLabel,
      items: [
        (ScheduleEnding.never, l10n.recurringCostEndsNever),
        (ScheduleEnding.times, l10n.recurringCostEndsTimes),
        (ScheduleEnding.day, l10n.recurringCostEndsDay),
      ],
      onChanged: (v) => onChanged(v ?? value),
    );
  }
}
