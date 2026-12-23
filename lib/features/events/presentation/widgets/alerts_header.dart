// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../providers/attention_providers.dart';
import '../attention_words.dart';

/// The title of the alerts, with the number the button in the bar shows and what it is made of.
class AlertsHeader extends ConsumerWidget {
  const AlertsHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attention = ref.watch(shownAttentionProvider);
    final texts = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(title, style: texts.titleSmall),
          if (attention.total > 0) ...[
            Badge.count(count: attention.total, maxCount: 99),
            Text(attentionWords(context.l10n, attention), style: texts.bodySmall),
          ],
        ],
      ),
    );
  }
}
