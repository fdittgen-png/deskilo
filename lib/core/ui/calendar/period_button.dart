// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';
import '../app_date_picker.dart';

/// Jump from the visible period to a business date without stepping through intervening weeks.
class PeriodButton extends StatelessWidget {
  const PeriodButton({super.key, required this.day, required this.onPick, required this.child});

  final DateTime day;
  final ValueChanged<DateTime> onPick;
  final Widget child;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('planning-period'),
    style: TextButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
    ),
    icon: const Icon(Icons.calendar_month_outlined),
    label: child,
    onPressed: () async {
      final picked = await showAppDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(day.year - 100),
        lastDate: DateTime(day.year + 100, 12, 31),
      );
      if (context.mounted && picked != null) onPick(picked);
    },
  );
}
