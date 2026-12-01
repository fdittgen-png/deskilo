// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the Business settings part of a customer link: the id an admin of
// the business gives a supplier who bills it, and the way to the links other
// businesses asked of it. Shown to an admin only.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/help_row.dart';
import '../../providers/workspace_providers.dart';

/// The id to give a supplier, and the requests, for an admin of the business.
class BusinessLinkTiles extends ConsumerWidget {
  const BusinessLinkTiles({super.key, required this.helpTopic});

  final String helpTopic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final member = ref.watch(myMemberProvider).value;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null || member == null) return const SizedBox.shrink();
    if (!(member.isAdmin || member.actsAsOwner)) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HelpRow(
          key: const ValueKey('business-link-id'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.badge_outlined),
          title: l10n.businessLinkIdTitle,
          topic: helpTopic,
          anchor: HelpAnchor.moneyBillingLink,
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.businessLinkIdSubtitle),
              const SizedBox(height: AppSpacing.xs),
              SelectableText(
                workspace.id,
                key: const ValueKey('business-link-id-value'),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
          trailing: IconButton(
            key: const ValueKey('business-link-id-copy'),
            tooltip: l10n.businessLinkIdCopy,
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: workspace.id));
              if (context.mounted) {
                AppSnack.success(context, l10n.businessLinkIdCopied);
              }
            },
          ),
        ),
        ListTile(
          key: const ValueKey('business-links-asked'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.link_outlined),
          title: Text(l10n.businessLinksAskedTitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.settingsCustomerLinks),
        ),
      ],
    );
  }
}
