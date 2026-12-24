// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/status_colors.dart';
import '../../providers/test_side_providers.dart';

/// A workspace name followed by PROD / DEV, in the colours of the Start page:
/// green filled says the space is real, orange outlined one to try things in.
/// Two spaces of one pair carry the same name, so the word is what tells them
/// apart.
class EnvironmentLabel extends StatelessWidget {
  const EnvironmentLabel(this.name, {required this.isProd, super.key});
  final String name;
  final bool isProd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final fill = isProd
        ? AppEnvironmentColors.productionOf(brightness)
        : AppEnvironmentColors.developmentOf(brightness);
    return Row(
      children: [
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: AppSpacing.sm),
        Container(
          key: ValueKey(isProd ? 'env-pill-prod' : 'env-pill-dev'),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
          decoration: BoxDecoration(
            color: isProd ? fill : Colors.transparent,
            borderRadius: AppRadius.lgAll,
            border: isProd
                ? null
                : Border.all(color: fill.withValues(alpha: .4)),
          ),
          child: Text(
            isProd
                ? (l10n.profilesPairProd)
                : (l10n.profilesPairDev),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(
                  color: isProd
                      ? AppStatusColors.onSuccessOf(brightness)
                      : fill,
                )
                .strong,
          ),
        ),
      ],
    );
  }
}

/// Where a conversation takes place, on one line; with the mark when that is the test side of a business of mine.
class ConversationPlace extends ConsumerWidget {
  const ConversationPlace(this.place, {required this.workspaceId, this.style, super.key});

  /// The words: the business, and what the conversation is about.
  final String place;

  /// The business the conversation belongs to; null for one between two people, or on another server.
  final String? workspaceId;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(testSideIdsProvider).contains(workspaceId)
      ? DefaultTextStyle.merge(style: style, child: EnvironmentLabel(place, isProd: false))
      : Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
}
