// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- on a teacher's or a supplier's record, one line: the DesKilo business it is, where the link stands,
// and a door to the task. In the task the host types the link code that business gave it and asks; an admin of the
// business confirms or refuses (1108). While a link is asked or confirmed the task says where it stands and can end it,
// after a question that names the teacher or supplier. One request id per intention: pressing Ask again after a lost
// answer asks once. A typed code is work of the task: leaving with it asks first. The link reads and grants nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_party_link_texts.dart';

/// Where [live] stands, in words: the business once confirmed, else its state.
String _liveText(AppLocalizations l10n, PartyLink live) => switch (live) {
  PartyLink(state: BillingPartyLinkState.confirmed, :final business) when business.isNotEmpty =>
    l10n.billingCustomerLinkedTo(business),
  PartyLink(state: BillingPartyLinkState.confirmed) => l10n.billingCustomerLinkVerified,
  _ => billingPartyLinkStateText(l10n, live.state),
};

class PartyLinkCard extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final links = ref.watch(partyLinksProvider((workspaceId, kind)));
    final live = links.value?.where((l) => l.subjectId == subjectId && l.isLive).firstOrNull;
    return Card(
      key: ValueKey('party-link-card-$subjectId'),
      child: ListTile(
        leading: const Icon(Icons.link_outlined),
        title: Text(l10n.partyLinkTitle),
        subtitle: AsyncReadBody.part(
          value: links,
          retryKey: const ValueKey('party-link-retry'),
          onRetry: () => ref.invalidate(partyLinksProvider((workspaceId, kind))),
          refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
          data: (_) => Text(
            live == null ? l10n.billingCustomerLinkNone : _liveText(l10n, live),
            key: const ValueKey('party-link-state'),
          ),
        ),
        trailing: TextButton(
          key: const ValueKey('party-link-open'),
          onPressed: () => showTask<void>(
            context,
            size: TaskSize.short,
            // asked again for the same teacher or supplier, the open task is the one shown
            sessionKey: ('party-link', workspaceId, subjectId),
            builder: (_) =>
                _PartyLinkTask(workspaceId: workspaceId, kind: kind, subjectId: subjectId, subjectName: subjectName),
          ),
          child: Text(l10n.billingCustomerManage),
        ),
      ),
    );
  }
}

class _PartyLinkTask extends ConsumerStatefulWidget {
  const _PartyLinkTask({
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
  ConsumerState<_PartyLinkTask> createState() => _PartyLinkTaskState();
}

class _PartyLinkTaskState extends ConsumerState<_PartyLinkTask> {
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

  /// Runs [act] with the task busy, and says what it refused.
  Future<String?> _busyWith<T>(Future<CommandOutcome<T>> Function() act) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await act();
    if (mounted) {
      setState(() {
        _busy = false;
        _problem = billingPartyLinkProblemText<T>(context.l10n, outcome);
      });
    }
    ref.invalidate(partyLinksProvider(_key));
    return _problem;
  }

  Future<void> _ask() async {
    final problem = await _busyWith<PartyLink>(
      () => ref
          .read(partyLinkCommandProvider)
          .request(widget.workspaceId, widget.kind, widget.subjectId, _code.text, _requestId),
    );
    if (!mounted || problem != null) return;
    // the next request is another intention; the code was sent, nothing typed is left to lose
    _requestId = newRequestId();
    _code.clear();
    TaskSession.maybeOf(context)?.completed();
  }

  Future<void> _end(PartyLink link) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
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
    await _busyWith<void>(() => ref.read(partyLinkCommandProvider).revoke(link.id));
  }

  /// #4690 step 4 -- the host shares (or withdraws) a teacher's classes held with the teacher's business.
  /// #4795 -- saved the moment the switch changes: null when saved, else the sentence shown under the switch.
  Future<String?> _shareHours(PartyLink link, {required bool share}) async {
    final l10n = context.l10n;
    final outcome = await ref.read(partyLinkCommandProvider).shareHours(link.id, share: share);
    ref.invalidate(partyLinksProvider(_key));
    return billingPartyLinkProblemText<void>(l10n, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dates = personalFormatOf(context).dates(DateShape.date);
    final links = ref.watch(partyLinksProvider(_key));
    final live = links.value?.where((l) => l.subjectId == widget.subjectId && l.isLive).firstOrNull;
    return TaskChoice(
      key: const ValueKey('party-link-task'),
      title: l10n.partyLinkTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.subjectName, style: theme.textTheme.titleMedium),
          const FormGap.small(),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(problem, key: const ValueKey('party-link-problem'),
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          AsyncReadBody.part(
            value: links,
            retryKey: const ValueKey('party-link-task-retry'),
            onRetry: () => ref.invalidate(partyLinksProvider(_key)),
            refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
            data: (_) => live != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ListTile(
                    key: ValueKey('party-link-live-${live.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(_liveText(l10n, live), key: const ValueKey('party-link-live-title')),
                    subtitle: Text(l10n.businessLinkAskedOn(dates.format(live.requestedAt))),
                    trailing: TextButton(
                      key: const ValueKey('party-link-end'),
                      onPressed: _busy ? null : () => _end(live),
                      child: Text(l10n.businessLinkEnd),
                    ),
                  ),
                  // #4690 step 4 -- a teacher's classes held, read by their business only when the host says so
                  if (live.kind == PartyLinkKind.teacher && live.state == BillingPartyLinkState.confirmed)
                    AppCommitSwitchRow(
                      key: const ValueKey('party-link-share-hours'),
                      title: l10n.partyLinkShareHours(live.business),
                      value: live.hoursShared,
                      onCommit: _busy ? null : (share) => _shareHours(live, share: share),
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
                    ],
                  ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('party-link-close'),
          // through the task's own way out: a typed code asks before it is dropped
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (links.hasValue && live == null)
          FilledButton(
            key: const ValueKey('party-link-ask'),
            onPressed: _busy ? null : _ask,
            child: Text(l10n.billingCustomerLinkSend),
          ),
      ],
    );
  }
}
