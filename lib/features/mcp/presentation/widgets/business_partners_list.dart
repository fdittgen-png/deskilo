// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The partners on other servers of a business that moved, for its owner: whom the old server told, whom somebody has to tell, and who
// agreed to the new server. From the new server each line leads to the supplier or the customer, where the invitation is made.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../workspace/domain/business_partners.dart';
import '../../providers/business_partners_providers.dart';

/// The list; nothing for a business without partners on other servers.
class BusinessPartnersList extends ConsumerWidget {
  const BusinessPartnersList(this.workspaceId, {super.key});

  final String workspaceId;

  /// How far [one] is, in words.
  String _news(BuildContext context, BusinessPartner one) {
    final l10n = context.l10n;
    return switch (one.news) {
      PartnerNews.told => switch (one.toldAt) {
        final day? => l10n.movePartnerTold(appFormatOf(context).date(day)),
        null => l10n.movePartnerOnItsWay,
      },
      PartnerNews.onItsWay => l10n.movePartnerOnItsWay,
      PartnerNews.notReached => l10n.movePartnerNotReached,
      PartnerNews.waits => l10n.movePartnerUnknown,
      PartnerNews.agreed => l10n.movePartnerAgreed,
    };
  }

  /// Opens the record of [one], where its invitation is made, and reads again afterwards.
  Future<void> _open(BuildContext context, WidgetRef ref, BusinessPartner one) async {
    await context.push<void>(one.supplier ? '/money/suppliers/${Uri.encodeComponent(one.partyId)}' : Routes.moneyCustomer(one.partyId));
    if (context.mounted) ref.invalidate(businessPartnersProvider(workspaceId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<BusinessPartners?>.part(
      value: ref.watch(businessPartnersProvider(workspaceId)),
      onRetry: () => ref.invalidate(businessPartnersProvider(workspaceId)),
      retryKey: const ValueKey('move-partners-retry'),
      refusal: (error) => knownRefusalText(l10n, error),
      data: (read) => read == null || read.partners.isEmpty
          ? const SizedBox.shrink()
          : Column(
              key: const ValueKey('move-partners'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.lg),
                SectionHeading(l10n.movePartnersTitle),
                Text(read.left ? l10n.movePartnersIntroLeft : l10n.movePartnersIntroArrived),
                for (final one in read.partners) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(one.name, style: Theme.of(context).textTheme.titleSmall),
                  Text(_news(context, one), key: ValueKey('move-partner-${one.linkId}')),
                  if (!read.left && one.news != PartnerNews.agreed)
                    TextButton(
                      key: ValueKey('move-partner-invite-${one.linkId}'),
                      onPressed: () => _open(context, ref, one),
                      child: Text(l10n.movePartnerInvite(one.name)),
                    ),
                ],
              ],
            ),
    );
  }
}
