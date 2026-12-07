// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- on `/settings/customer-links`, the teachers' and suppliers' links other businesses asked of this one
// (1109), for its admin: who asks, for which teacher or supplier, the state and the day; confirm, refuse or end. A
// list that could not be read says so: it is never shown as "nobody asked".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_party_link_texts.dart';

class AskedPartyLinks extends ConsumerStatefulWidget {
  const AskedPartyLinks({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<AskedPartyLinks> createState() => _AskedPartyLinksState();
}

class _AskedPartyLinksState extends ConsumerState<AskedPartyLinks> {
  bool _busy = false;

  Future<void> _run(Future<CommandOutcome<void>> Function() action) async {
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
    ref.invalidate(askedPartyLinksProvider(widget.workspaceId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final asked = ref.watch(askedPartyLinksProvider(widget.workspaceId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: AppSpacing.mdAll,
          child: Text(l10n.partyLinksAskedTitle, style: Theme.of(context).textTheme.titleSmall),
        ),
        AsyncReadBody.part(
          value: asked,
          refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
          retryKey: const ValueKey('party-links-asked-retry'),
          onRetry: () => ref.invalidate(askedPartyLinksProvider(widget.workspaceId)),
          data: (all) => all.isEmpty
              ? ListTile(
                  key: const ValueKey('party-links-asked-empty'),
                  leading: const Icon(Icons.link_off_outlined),
                  title: Text(l10n.businessLinksAskedEmpty),
                )
              : Column(children: [for (final link in all) _tile(context, link)]),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, AskedPartyLink link) {
    final l10n = context.l10n;
    final commands = ref.read(partyLinkCommandProvider);
    final day = personalFormatOf(context).dates(DateShape.date).format(link.requestedAt);
    return ListTile(
      key: ValueKey('party-link-asked-${link.id}'),
      title: Text(switch (link.kind) {
        PartyLinkKind.teacher => l10n.partyLinkAskedTeacher(link.host, link.subject),
        PartyLinkKind.supplier => l10n.partyLinkAskedSupplier(link.host, link.subject),
      }),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${billingPartyLinkStateText(l10n, link.state)} · ${l10n.businessLinkAskedOn(day)}'),
          if (link.state == BillingPartyLinkState.requested)
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  key: ValueKey('party-link-refuse-${link.id}'),
                  onPressed: _busy ? null : () => _run(() => commands.decide(link.id, accept: false)),
                  child: Text(l10n.businessLinkRefuse),
                ),
                FilledButton(
                  key: ValueKey('party-link-confirm-${link.id}'),
                  onPressed: _busy ? null : () => _run(() => commands.decide(link.id, accept: true)),
                  child: Text(l10n.businessLinkConfirm),
                ),
              ],
            ),
        ],
      ),
      trailing: link.state == BillingPartyLinkState.confirmed
          ? TextButton(
              key: ValueKey('party-link-asked-end-${link.id}'),
              onPressed: _busy ? null : () => _run(() => commands.revoke(link.id)),
              child: Text(l10n.businessLinkEnd),
            )
          : null,
    );
  }
}
