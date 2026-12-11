// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the Business settings part of a customer link: the way to the link
// codes an admin of the business gives a supplier who bills it (#4565), and to
// the links other businesses asked of it. Shown to an admin only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/help_row.dart';
import '../../providers/workspace_providers.dart';

/// The codes to give a supplier, and the requests, for an admin of the business.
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
          key: const ValueKey('business-link-codes'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.key_outlined),
          title: l10n.businessLinkCodesTitle,
          topic: helpTopic,
          anchor: MoneyHelpAnchor.moneyBillingLink,
          subtitle: Text(l10n.businessLinkCodesSubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.settingsCustomerLinks),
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
