// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- on a teacher's or a supplier's record, one line: the DesKilo business it is, where the link stands,
// and a door to the task. In the task the host types the link code that business gave it and asks; an admin of the
// business confirms or refuses (1108). While a link is asked or confirmed the task says where it stands and can end it,
// after a question that names the teacher or supplier. One request id per intention: pressing Ask again after a lost
// answer asks once. A typed code is work of the task: leaving with it asks first. The link reads and grants nothing.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierDraft;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/failure/saved_as_seen.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/supplier_commands.dart';
import '../../domain/business_link.dart' show NewLinkedRecordKind;
import '../../domain/counterpart.dart' show CounterpartSide;
import '../../domain/linked_details.dart';
import '../../domain/party_link.dart';
import '../../domain/remote_link.dart' show RemoteSide;
import '../../domain/supplier_saved_values.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/supplier_providers.dart';
import '../other_server/connect_business.dart';
import '../other_server/remote_link_section.dart' show RemoteLinkSection, remoteLinkShown;
import 'billing_party_link_texts.dart';
import 'link_auto_accept_row.dart';
import 'link_refusal_told_row.dart';
import 'linked_business_details.dart';
import 'linked_business_write.dart';
import 'shared_hours_row.dart';
import 'supplier_moved_words.dart';

/// Where [live] stands, in words; the business has an invented name while the app is being filmed.
String _liveText(BuildContext context, WidgetRef ref, PartyLink live) => liveLinkText(
  context.l10n,
  personalFormatOf(context).dates(DateShape.date).format,
  state: live.state,
  business: filmedName(ref, live.subjectId, live.business),
  requestedAt: live.requestedAt,
  decidedAt: live.decidedAt,
);

/// The card "Linked business" on the record of a teacher or a supplier.
class PartyLinkCard extends ConsumerWidget {
  const PartyLinkCard({
    super.key,
    required this.workspaceId,
    required this.kind,
    required this.subjectId,
    required this.subjectName,
    this.supplier,
  });

  final String workspaceId;
  final PartyLinkKind kind;
  final String subjectId;
  final String subjectName;

  /// The supplier the card stands on: its details are compared with those of the linked business. Null on a teacher.
  final Supplier? supplier;

  /// Opens the link with a business on this server: its code, its state, its end.
  void _manage(BuildContext context) => showTask<void>(
    context,
    size: TaskSize.short,
    // asked again for the same teacher or supplier, the open task is the one shown
    sessionKey: ('party-link', workspaceId, subjectId),
    builder: (_) =>
        _PartyLinkTask(workspaceId: workspaceId, kind: kind, subjectId: subjectId, subjectName: subjectName),
  );

  /// Saves the details [taken] from the linked business in [seen]; the suppliers are read again either way.
  Future<String?> _useTheirs(BuildContext context, WidgetRef ref, Supplier seen, List<DetailDifference> taken) async {
    final l10n = context.l10n;
    // the page's own list: were it filmed from now on, the invented supplier would differ and nothing would be saved
    final outcome = await ref
        .read(supplierCommandProvider)
        .takeTheirs(workspaceId, seen, taken, readAgain: () => ref.refresh(suppliersProvider(workspaceId).future));
    if (context.mounted) ref.invalidate(suppliersProvider(workspaceId));
    return switch (outcome) {
      CommandDone() => null,
      CommandRefused(refusal: Refusal(cause: TakeDetailsRefusal(:final kind))) => switch (kind) {
        TakeDetailsRefusalKind.changed => l10n.linkedDetailsChanged,
        TakeDetailsRefusalKind.taxIdTaken => l10n.linkedDetailsTaxTaken,
      },
      // the comparison is made again with what is stored now, so the next press decides over these values
      CommandRefused(refusal: Refusal(cause: ValuesChangedMeanwhile(:final values))) when context.mounted => [
        l10n.linkedDetailsNotSaved,
        for (final value in values)
          supplierMovedWords(context, value, seen: supplierSavedValues(SupplierDraft.of(seen))).sentence,
      ].join(' '),
      CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? l10n.failureServerNoAnswer,
      _ => causeUnknown(l10n, l10n.linkedDetailsNotSaved),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final links = ref.watch(partyLinksProvider((workspaceId, kind)));
    final live = links.value?.where((l) => l.subjectId == subjectId && l.isLive).firstOrNull;
    final elsewhere = kind == PartyLinkKind.supplier && remoteLinkShown(ref, workspaceId, subjectId);
    return Card(
      key: ValueKey('party-link-card-$subjectId'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ListTile(
        leading: const Icon(Icons.link_outlined),
        title: Text(l10n.linkedBusinessTitle),
        subtitle: AsyncReadBody.part(
          value: links,
          retryKey: const ValueKey('party-link-retry'),
          onRetry: () => ref.invalidate(partyLinksProvider((workspaceId, kind))),
          refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
          data: (_) => live == null && elsewhere
              ? const SizedBox.shrink()
              : Text(
                  live == null ? l10n.billingCustomerLinkNone : _liveText(context, ref, live),
                  key: const ValueKey('party-link-state'),
                ),
        ),
        trailing: kind == PartyLinkKind.supplier
            ? ConnectBusinessButton(
                key: const ValueKey('party-link-open'),
                workspaceId: workspaceId,
                party: (side: RemoteSide.buyer, id: subjectId),
                linkedHere: live != null,
                onHere: () => _manage(context),
              )
            : TextButton(
                key: const ValueKey('party-link-open'),
                onPressed: () => _manage(context),
                child: Text(l10n.billingCustomerManage),
              ),
      ),
        if (kind == PartyLinkKind.supplier)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: RemoteLinkSection(workspaceId: workspaceId, party: (side: RemoteSide.buyer, id: subjectId)),
          ),
        if ((live, supplier) case (PartyLink(state: BillingPartyLinkState.confirmed, :final id), final mine?))
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.md),
            child: LinkedBusinessDetails(
              key: ValueKey('linked-business-$id'),
              linkId: id,
              mine: supplierDetails(mine),
              region: mine.subdivision,
              onUse: (taken) => _useTheirs(context, ref, mine, taken),
            ),
          ),
        if (live case final PartyLink link when link.hoursMissing != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
            child: SharedHoursMissing(link: link),
          ),
        if (kind == PartyLinkKind.supplier)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
            child: LinkedWriteButton(
              party: (workspaceId: workspaceId, kind: NewLinkedRecordKind.supplier, recordId: subjectId),
            ),
          ),
      ]),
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final links = ref.watch(partyLinksProvider(_key));
    final live = links.value?.where((l) => l.subjectId == widget.subjectId && l.isLive).firstOrNull;
    return TaskChoice(
      key: const ValueKey('party-link-task'),
      title: l10n.linkedBusinessTitle,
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
                    title: Text(_liveText(context, ref, live), key: const ValueKey('party-link-live-title')),
                    trailing: TextButton(
                      key: const ValueKey('party-link-end'),
                      onPressed: _busy ? null : () => _end(live),
                      child: Text(l10n.businessLinkEnd),
                    ),
                  ),
                  // #4690 step 4 -- a teacher's classes held, read by their business only when the host says so
                  if (live.kind == PartyLinkKind.teacher && live.state == BillingPartyLinkState.confirmed)
                    SharedHoursRow(
                      workspaceId: widget.workspaceId,
                      link: live,
                      enabled: !_busy,
                      // the engagements stand on the teacher's record under this task
                      onEngagements: () => Navigator.of(context).maybePop(),
                    ),
                  if (live.kind == PartyLinkKind.supplier && live.state == BillingPartyLinkState.confirmed)
                    LinkAutoAcceptRow(
                      workspaceId: widget.workspaceId,
                      linkId: live.id,
                      side: CounterpartSide.buyer,
                      subjectId: live.subjectId,
                      business: live.business,
                      auto: live.autoAccept,
                    ),
                  if (live.kind == PartyLinkKind.supplier && live.state == BillingPartyLinkState.confirmed)
                    LinkRefusalToldRow(
                      workspaceId: widget.workspaceId,
                      link: live,
                      name: filmedName(ref, live.subjectId, live.business),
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
