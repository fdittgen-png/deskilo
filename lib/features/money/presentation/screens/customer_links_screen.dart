// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the business asked (`/settings/customer-links`): the links other
// businesses asked of it, and its admin's answer. It reads who asks and for
// which customer, the state and the dates, nothing else of the seller. A list
// that could not be read says so: it is never shown as "nobody asked".
//
// [BusinessLinkTiles] is the Business settings part: the id an admin gives a
// supplier who bills the business, and the way to the requests.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../widgets/billing_party_link_texts.dart';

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
        ListTile(
          key: const ValueKey('business-link-id'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.badge_outlined),
          title: HelpDotTitle(
            l10n.businessLinkIdTitle,
            helpTopic,
            anchor: HelpAnchor.moneyBillingLink,
          ),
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

class CustomerLinksScreen extends ConsumerStatefulWidget {
  const CustomerLinksScreen({super.key});

  @override
  ConsumerState<CustomerLinksScreen> createState() =>
      _CustomerLinksScreenState();
}

class _CustomerLinksScreenState extends ConsumerState<CustomerLinksScreen> {
  bool _busy = false;

  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<void>> Function() action,
  ) async {
    setState(() => _busy = true);
    final outcome = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = context.l10n;
    switch (billingPartyLinkProblemText(l10n, outcome)) {
      case final problem?:
        AppSnack.error(context, problem);
      case null:
        AppSnack.success(context, l10n.businessLinkSaved);
    }
    ref.invalidate(askedBillingPartyLinksProvider(workspaceId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.businessLinksAskedTitle),
        actions: [
          HelpDot(
            l10n.businessLinksAskedTitle,
            anchor: HelpAnchor.moneyBillingLink,
          ),
        ],
      ),
      body: workspace == null
          ? const SizedBox.shrink()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: kReadingColumnWidth,
                ),
                child: _body(context, workspace.id),
              ),
            ),
    );
  }

  Widget _body(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final commands = ref.read(billingPartyLinkCommandProvider);
    final asked = ref.watch(askedBillingPartyLinksProvider(workspaceId));
    final dates = personalFormatOf(context).dates(DateShape.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: AppSpacing.mdAll,
          child: Text(l10n.businessLinksAskedIntro),
        ),
        Expanded(
          child: AsyncReadBody(
            value: asked,
            isEmpty: (all) => all.isEmpty,
            refusal: (error) => error is BillingPartyLinkRefusal
                ? l10n.businessLinkNotAllowed
                : null,
            retryKey: const ValueKey('customer-links-retry'),
            onRetry: () =>
                ref.invalidate(askedBillingPartyLinksProvider(workspaceId)),
            data: (all) {
              if (all.isEmpty) {
                return EmptyState(
                  key: const ValueKey('customer-links-empty'),
                  icon: Icons.link_off_outlined,
                  title: l10n.businessLinksAskedEmpty,
                );
              }
              return ListView.separated(
                itemCount: all.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final link = all[i];
                  final status =
                      '${billingPartyLinkStateText(l10n, link.state)} · '
                      '${l10n.businessLinkAskedOn(dates.format(link.requestedAt))}';
                  void decide({required bool accept}) => _run(
                    workspaceId,
                    () => commands.decide(link.id, accept: accept),
                  );
                  return ListTile(
                    key: ValueKey('customer-link-${link.id}'),
                    title: Text(
                      l10n.businessLinkAskedLine(link.seller, link.customer),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(status),
                        if (link.state == BillingPartyLinkState.requested)
                          OverflowBar(
                            alignment: MainAxisAlignment.end,
                            spacing: AppSpacing.sm,
                            children: [
                              TextButton(
                                key: ValueKey('customer-link-refuse-${link.id}'),
                                onPressed: _busy ? null : () => decide(accept: false),
                                child: Text(l10n.businessLinkRefuse),
                              ),
                              FilledButton(
                                key: ValueKey('customer-link-confirm-${link.id}'),
                                onPressed: _busy ? null : () => decide(accept: true),
                                child: Text(l10n.businessLinkConfirm),
                              ),
                            ],
                          ),
                      ],
                    ),
                    trailing: link.state == BillingPartyLinkState.confirmed
                        ? TextButton(
                            key: ValueKey('customer-link-end-${link.id}'),
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    workspaceId,
                                    () => commands.revoke(link.id),
                                  ),
                            child: Text(l10n.businessLinkEnd),
                          )
                        : null,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
