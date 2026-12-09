// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #814 — the booking gate's refusal under the window, in the error colour: why the confirm button is disabled.
// #4746 -- apart from the booking sheet's state.
import 'package:flutter/material.dart';

import '../../../../../core/theme/app_spacing.dart';

class BookingRefusalRow extends StatelessWidget {
  const BookingRefusalRow({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        key: const ValueKey('booking-gate-refusal'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: error),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: error)),
          ),
        ],
      ),
    );
  }
}
