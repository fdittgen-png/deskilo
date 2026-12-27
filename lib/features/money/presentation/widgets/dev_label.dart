// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/theme/status_colors.dart';
import '../../../../core/ui/kit/test_mark.dart';

/// A test business's name with the mark of one beside it, in the colour of test
/// data: it must never read as real money in Me.
class DevLabel extends StatelessWidget {
  const DevLabel({super.key, required this.name, this.small = false});
  final String name;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppEnvironmentColors.developmentOf(theme.brightness);
    final style = (small ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
        ?.copyWith(color: tone);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        const SizedBox(width: 6),
        const TestMark(key: ValueKey('dev-label-chip')),
      ],
    );
  }
}
