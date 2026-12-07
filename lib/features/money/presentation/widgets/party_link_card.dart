// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- on a teacher's or a supplier's record: the DesKilo business it is. The host types the link code that
// business gave it and asks; an admin of the business confirms or refuses (1108). While a link is asked or confirmed
// the card says where it stands and can end it, after a question that names the teacher or supplier. One request id
// per intention: pressing Ask again after a lost answer asks once. The link reads nothing and grants nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_party_link_texts.dart';

class PartyLinkCard extends ConsumerStatefulWidget {
  const PartyLinkCard({
    super.key,
    required this.workspaceId,
    required this.kind,
    required this.subjectId,
    required this.subjectName,
  });

  final String workspaceId;
  final PartyLinkKind kind;
  final String subjectId;
  final String subjectName;

  @override
  ConsumerState<PartyLinkCard> createState() => _PartyLinkCardState();
}

class _PartyLinkCardState extends ConsumerState<PartyLinkCard> {
  final _code = TextEditingController();
  String _requestId = newRequestId();
  bool _busy = false;
  String? _problem;

  (String, PartyLinkKind) get _key => (widget.workspaceId, widget.kind);

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await ref
        .read(partyLinkCommandProvider)
        .request(widget.workspaceId, widget.kind, widget.subjectId, _code.text, _requestId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingPartyLinkProblemText(context.l10n, outcome);
    });
    if (_problem == null) {
      // the next request is another intention
      _requestId = newRequestId();
      _code.clear();
      ref.invalidate(partyLinksProvider(_key));
    }
  }

  Future<void> _end(PartyLink link) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ask) => AlertDialog(
        key: const ValueKey('party-link-end-ask'),
        title: Text(l10n.businessLinkEnd),
        content: Text(l10n.partyLinkEndAsk(widget.subjectName)),
        actions: [
          TextButton(
            key: const ValueKey('party-link-end-cancel'),
            onPressed: () => Navigator.of(ask).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('party-link-end-confirm'),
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
    final outcome = await ref.read(partyLinkCommandProvider).revoke(link.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingPartyLinkProblemText(context.l10n, outcome);
    });
    ref.invalidate(partyLinksProvider(_key));
  }

  Future<void> _shareHours(PartyLink link, {required bool share}) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await ref.read(partyLinkCommandProvider).shareHours(link.id, share: share);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingPartyLinkProblemText(context.l10n, outcome);
    });
    ref.invalidate(partyLinksProvider(_key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dates = personalFormatOf(context).dates(DateShape.date);
    final links = ref.watch(partyLinksProvider(_key));
    final live = links.value?.where((l) => l.subjectId == widget.subjectId && l.isLive).firstOrNull;
    return Card(
      key: ValueKey('party-link-card-${widget.subjectId}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.partyLinkTitle, style: theme.textTheme.titleSmall),
            const FormGap.small(),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(problem, key: const ValueKey('party-link-problem'),
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
            AsyncReadBody.part(
              value: links,
              retryKey: const ValueKey('party-link-retry'),
              onRetry: () => ref.invalidate(partyLinksProvider(_key)),
              refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
              data: (_) => live != null
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ListTile(
                      key: ValueKey('party-link-live-${live.id}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        switch (live) {
                          PartyLink(state: BillingPartyLinkState.confirmed, :final business) when business.isNotEmpty =>
                            l10n.billingCustomerLinkedTo(business),
                          PartyLink(state: BillingPartyLinkState.confirmed) => l10n.billingCustomerLinkVerified,
                          _ => billingPartyLinkStateText(l10n, live.state),
                        },
                        key: const ValueKey('party-link-live-title'),
                      ),
                      subtitle: Text(l10n.businessLinkAskedOn(dates.format(live.requestedAt))),
                      trailing: TextButton(
                        key: const ValueKey('party-link-end'),
                        onPressed: _busy ? null : () => _end(live),
                        child: Text(l10n.businessLinkEnd),
                      ),
                    ),
                    // #4690 step 4 -- a teacher's classes held, read by their business only when the host says so
                    if (live.kind == PartyLinkKind.teacher && live.state == BillingPartyLinkState.confirmed)
                      SwitchListTile(
                        key: const ValueKey('party-link-share-hours'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.partyLinkShareHours(live.business)),
                        value: live.hoursShared,
                        onChanged: _busy ? null : (share) => _shareHours(live, share: share),
                      ),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(switch (widget.kind) {
                          PartyLinkKind.teacher => l10n.partyLinkIntroTeacher,
                          PartyLinkKind.supplier => l10n.partyLinkIntroSupplier,
                        }),
                        const FormGap(),
                        AppTextField(
                          key: const ValueKey('party-link-code'),
                          controller: _code,
                          label: l10n.billingCustomerLinkCodeField,
                          // another code is another intention
                          onChanged: (_) => _requestId = newRequestId(),
                        ),
                        const FormGap.small(),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: FilledButton(
                            key: const ValueKey('party-link-ask'),
                            onPressed: _busy ? null : _ask,
                            child: Text(l10n.billingCustomerLinkSend),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
