// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the seller links a billing customer to the business it is: it types
// the link code the business gave it (#4565) and asks; the business confirms or
// refuses.
// While a link is asked or confirmed the task shows where it stands and can
// end it, after a question that names the customer. One request id per
// intention: pressing Ask again after a lost answer asks once. A typed code is
// work of the task: leaving with it asks first.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_party_link_texts.dart';

Future<void> showBillingPartyLinkDialog(
  BuildContext context, {
  required String workspaceId,
  required BillingParty customer,
}) => showTask<void>(
  context,
  size: TaskSize.short,
  // asked again for the same customer, the open task is the one shown
  sessionKey: ('billing-link', workspaceId, customer.subjectId),
  builder: (_) =>
      _BillingPartyLinkDialog(workspaceId: workspaceId, customer: customer),
);

class _BillingPartyLinkDialog extends ConsumerStatefulWidget {
  const _BillingPartyLinkDialog({
    required this.workspaceId,
    required this.customer,
  });

  final String workspaceId;
  final BillingParty customer;

  @override
  ConsumerState<_BillingPartyLinkDialog> createState() =>
      _BillingPartyLinkDialogState();
}

class _BillingPartyLinkDialogState
    extends ConsumerState<_BillingPartyLinkDialog> {
  final _code = TextEditingController();
  String _requestId = newRequestId();
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _reload() =>
      ref.invalidate(billingPartyLinksProvider(widget.workspaceId));

  /// Reads the links again: what an act said before no longer stands over
  /// the answer.
  void _retry() {
    setState(() => _problem = null);
    _reload();
  }

  Future<void> _ask() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await ref
        .read(billingPartyLinkCommandProvider)
        .request(
          widget.workspaceId,
          widget.customer.subjectId,
          _code.text,
          _requestId,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingPartyLinkProblemText(context.l10n, outcome);
    });
    if (_problem == null) {
      // The next request is another intention.
      _requestId = newRequestId();
      _code.clear();
      // the code was sent: nothing typed is left to lose
      TaskSession.maybeOf(context)?.completed();
      _reload();
    }
  }

  /// Ends [link] once the person confirmed it: the question names the
  /// customer and what ends.
  Future<void> _end(BillingPartyLink link) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (ask) => AlertDialog(
        key: const ValueKey('billing-link-end-ask'),
        title: Text(l10n.businessLinkEnd),
        content: Text(l10n.billingCustomerLinkEndAsk(widget.customer.displayName)),
        actions: [
          TextButton(
            key: const ValueKey('billing-link-end-cancel'),
            onPressed: () => Navigator.of(ask).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('billing-link-end-confirm'),
            onPressed: () => Navigator.of(ask).pop(true),
            child: Text(l10n.businessLinkEnd),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await ref
        .read(billingPartyLinkCommandProvider)
        .revoke(link.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingPartyLinkProblemText(context.l10n, outcome);
    });
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dates = personalFormatOf(context).dates(DateShape.date);
    final links = ref.watch(billingPartyLinksProvider(widget.workspaceId));
    final live = links.value
        ?.where((l) => l.subjectId == widget.customer.subjectId && l.isLive)
        .firstOrNull;
    return TaskChoice(
      key: const ValueKey('billing-link-dialog'),
      title: l10n.billingCustomerLinkAction,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.customer.displayName,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              HelpDot(
                l10n.billingCustomerLinkAction,
                anchor: MoneyHelpAnchor.moneyBillingLink,
              ),
            ],
          ),
          const FormGap.small(),
          Text(l10n.billingCustomerLinkIntro),
          const FormGap(),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                problem,
                key: const ValueKey('billing-link-problem'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          AsyncReadBody.part(
            value: links,
            retryKey: const ValueKey('billing-link-retry'),
            onRetry: _retry,
            refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
            data: (_) => live != null
                ? ListTile(
                    key: ValueKey('billing-link-live-${live.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      switch (live) {
                        // #4640 -- a confirmed link names the business (1101)
                        BillingPartyLink(state: BillingPartyLinkState.confirmed, :final business)
                            when business.isNotEmpty =>
                          l10n.billingCustomerLinkedTo(
                            ref.watch(recordingPrivacyProvider)
                                ? recordingName(widget.customer.subjectId, business)
                                : business,
                          ),
                        BillingPartyLink(state: BillingPartyLinkState.confirmed) => l10n.billingCustomerLinkVerified,
                        _ => billingPartyLinkStateText(l10n, live.state),
                      },
                      key: const ValueKey('billing-link-live-title'),
                    ),
                    subtitle: Text(
                      l10n.businessLinkAskedOn(dates.format(live.requestedAt)),
                    ),
                    trailing: TextButton(
                      key: const ValueKey('billing-link-end'),
                      onPressed: _busy ? null : () => _end(live),
                      child: Text(l10n.businessLinkEnd),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.billingCustomerLinkNone),
                      const FormGap(),
                      AppTextField(
                        key: const ValueKey('billing-link-code'),
                        controller: _code,
                        label: l10n.billingCustomerLinkCodeField,
                        // another code is another intention
                        onChanged: (_) => _requestId = newRequestId(),
                      ),
                    ],
                  ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('billing-link-close'),
          // through the task's own way out: a typed code asks before it is dropped
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (links.hasValue && live == null)
          FilledButton(
            key: const ValueKey('billing-link-ask'),
            onPressed: _busy ? null : _ask,
            child: Text(l10n.billingCustomerLinkSend),
          ),
      ],
    );
  }
}
