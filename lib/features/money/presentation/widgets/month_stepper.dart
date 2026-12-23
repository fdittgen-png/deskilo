// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One month with an arrow on each side, as the statement page has it: no month is ever typed.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';

/// Shows [month] by its name and steps one month back or forward ([onShift] gets -1 or 1); forward waits when [isLatest].
class MonthStepper extends StatelessWidget {
  const MonthStepper({
    required this.month,
    required this.isLatest,
    required this.onShift,
    required this.previousKey,
    required this.nextKey,
    super.key,
  });

  final DateTime month;
  final bool isLatest;
  final ValueChanged<int> onShift;
  final Key previousKey;
  final Key nextKey;

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return Row(
      children: [
        IconButton(
          key: previousKey,
          tooltip: words.previousMonthTooltip,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onShift(-1),
        ),
        Expanded(
          child: Text(
            appFormatOf(context).dates(DateShape.monthYear).format(month),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          key: nextKey,
          tooltip: words.nextMonthTooltip,
          icon: const Icon(Icons.chevron_right),
          onPressed: isLatest ? null : () => onShift(1),
        ),
      ],
    );
  }
}
