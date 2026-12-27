// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

/// The month an invoice is for, with a step back and a step forward; [onNext] is null at the last month offered.
class InvoicePeriodRow extends StatelessWidget {
  const InvoicePeriodRow({super.key, required this.monthLabel, required this.onPrevious, required this.onNext});

  final String monthLabel;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
        key: const ValueKey('invoice-period-prev'),
        icon: const Icon(Icons.chevron_left),
        onPressed: onPrevious,
      ),
      Expanded(
        child: Text(
          monthLabel,
          key: const ValueKey('invoice-period-label'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton(
        tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
        key: const ValueKey('invoice-period-next'),
        icon: const Icon(Icons.chevron_right),
        onPressed: onNext,
      ),
    ],
  );
}
