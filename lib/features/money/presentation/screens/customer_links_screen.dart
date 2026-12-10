// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the business asked (`/settings/customer-links`): the link codes its
// admin makes for suppliers (#4565), the links other businesses asked of it, and
// its admin's answer. It reads who asks and for
// which customer, the state and the dates, nothing else of the seller. A list
// that could not be read says so: it is never shown as "nobody asked".
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_party_link_commands.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../widgets/asked_party_links.dart';
import '../widgets/billing_party_link_texts.dart';
import 'money_view_data.dart';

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
    final workspace = MoneyViewData.gates(ref).workspace;
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.businessLinksAskedTitle),
        actions: [
          HelpDot(
            l10n.businessLinksAskedTitle,
            anchor: MoneyHelpAnchor.moneyBillingLink,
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

  Future<void> _makeCode(String workspaceId) async {
    setState(() => _busy = true);
    final outcome = await ref
        .read(billingPartyLinkCommandProvider)
        .makeCode(workspaceId, newRequestId());
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(billingPartyLinkCodesProvider(workspaceId));
    final l10n = context.l10n;
    switch (outcome) {
      case CommandDone(value: (code: final code, text: final text?)):
        await _showCode(text, code);
      case _:
        AppSnack.error(
          context,
          billingPartyLinkProblemText(l10n, outcome) ?? l10n.businessLinkFailed,
        );
    }
  }

  Future<void> _showCode(String text, BillingPartyLinkCode code) {
    final l10n = context.l10n;
    final until = personalFormatOf(context).dates(DateShape.date).format(code.expiresAt);
    return showAppDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: const ValueKey('customer-link-code-made'),
        scrollable: true,
        title: Text(l10n.businessLinkCodeMadeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.businessLinkCodeMadeBody(until)),
            const SizedBox(height: AppSpacing.md),
            SelectableText(
              text,
              key: const ValueKey('customer-link-code-value'),
              style: Theme.of(dialog).textTheme.headlineSmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('customer-link-code-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (dialog.mounted) AppSnack.success(dialog, l10n.businessLinkCodeCopied);
            },
            child: Text(l10n.businessLinkCodeCopy),
          ),
          FilledButton(
            key: const ValueKey('customer-link-code-close'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  Widget _codes(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final codes = ref.watch(billingPartyLinkCodesProvider(workspaceId));
    final dates = personalFormatOf(context).dates(DateShape.date);
    final now = ref.watch(clockProvider).now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(l10n.businessLinkCodesTitle, style: Theme.of(context).textTheme.titleMedium),
          trailing: FilledButton(
            key: const ValueKey('customer-link-code-make'),
            onPressed: _busy ? null : () => _makeCode(workspaceId),
            child: Text(l10n.businessLinkCodeMake),
          ),
        ),
        AsyncReadBody.part(
          value: codes,
          retryKey: const ValueKey('customer-link-codes-retry'),
          onRetry: () => ref.invalidate(billingPartyLinkCodesProvider(workspaceId)),
          refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
          data: (all) => all.isEmpty
              ? ListTile(
                  key: const ValueKey('customer-link-codes-empty'),
                  title: Text(l10n.businessLinkCodesEmpty),
                )
              : Column(
                  children: [
                    for (final code in all)
                      _codeTile(l10n, workspaceId, code, code.stateAt(now), dates.format),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _codeTile(
    AppLocalizations l10n,
    String workspaceId,
    BillingPartyLinkCode code,
    BillingPartyLinkCodeState state,
    String Function(DateTime) date,
  ) => ListTile(
    key: ValueKey('customer-link-code-${code.id}'),
    title: Text(l10n.businessLinkCodeMadeOn(date(code.createdAt))),
    subtitle: Text(switch (state) {
      BillingPartyLinkCodeState.open => l10n.businessLinkCodeOpen(date(code.expiresAt)),
      BillingPartyLinkCodeState.used => l10n.businessLinkCodeUsed,
      BillingPartyLinkCodeState.revoked => l10n.businessLinkCodeRevoked,
      BillingPartyLinkCodeState.expired => l10n.businessLinkCodeExpired,
    }),
    trailing: state == BillingPartyLinkCodeState.open
        ? TextButton(
            key: ValueKey('customer-link-code-revoke-${code.id}'),
            onPressed: _busy
                ? null
                : () async {
                    await _run(
                      workspaceId,
                      () => ref.read(billingPartyLinkCommandProvider).revokeCode(code.id),
                    );
                    ref.invalidate(billingPartyLinkCodesProvider(workspaceId));
                  },
            child: Text(l10n.badgeRevoke),
          )
        : null,
  );

  Widget _body(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final commands = ref.read(billingPartyLinkCommandProvider);
    final asked = ref.watch(askedBillingPartyLinksProvider(workspaceId));
    final dates = personalFormatOf(context).dates(DateShape.date);
    return ListView(
      children: [
        _codes(context, workspaceId),
        const Divider(),
        Padding(
          padding: AppSpacing.mdAll,
          child: Text(l10n.businessLinksAskedIntro),
        ),
        AsyncReadBody.part(
          value: asked,
          refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
          retryKey: const ValueKey('customer-links-retry'),
          onRetry: () =>
              ref.invalidate(askedBillingPartyLinksProvider(workspaceId)),
          data: (all) => all.isEmpty
              ? ListTile(
                  key: const ValueKey('customer-links-empty'),
                  leading: const Icon(Icons.link_off_outlined),
                  title: Text(l10n.businessLinksAskedEmpty),
                )
              : Column(
                  children: [
                    for (final link in all)
                      _askedTile(l10n, workspaceId, commands, link, dates.format),
                  ],
                ),
        ),
        const Divider(), AskedPartyLinks(workspaceId: workspaceId), // #4690 the teachers' and suppliers' links
      ],
    );
  }

  Widget _askedTile(
    AppLocalizations l10n,
    String workspaceId,
    BillingPartyLinkCommands commands,
    AskedBillingPartyLink link,
    String Function(DateTime) date,
  ) {
    final status =
        '${billingPartyLinkStateText(l10n, link.state)} · '
        '${l10n.businessLinkAskedOn(date(link.requestedAt))}';
    void decide({required bool accept}) => _run(
      workspaceId,
      () => commands.decide(link.id, accept: accept),
    );
    return ListTile(
      key: ValueKey('customer-link-${link.id}'),
      title: Text(l10n.businessLinkAskedLine(link.seller, link.customer)),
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
                  : () => _run(workspaceId, () => commands.revoke(link.id)),
              child: Text(l10n.businessLinkEnd),
            )
          : null,
    );
  }
}
