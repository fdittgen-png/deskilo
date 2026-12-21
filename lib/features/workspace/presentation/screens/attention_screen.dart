// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — one place that answers *does anything need me?*
//
// `docs/ux/DECISION_SURFACE.md` is the design pass this implements. Its
// rule decides what may appear:
//
//   A line appears here only when a person must decide or act. A number
//   nobody can act on is information, and information belongs to the
//   screen that owns it.
//
// So there is no occupancy here, no balance, no unread count. Eight
// signals went in and four stayed out, and that ratio is the design: a
// surface that ranks everything ranks nothing.
//
// **It sits beside the alerts face rather than replacing it.** The
// document asks the product whether replacing is right — two places
// that rank the same requests will disagree the week somebody adds a
// row to one of them — and says it is a decision to take deliberately
// rather than by implication. Behind a Platform flag that is OFF by
// default, nothing changes for anybody until an owner asks for it, and
// the question stays open.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/attention.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/attention_providers.dart';
import '../../providers/workspace_providers.dart';
import '../feature_names.dart';
import '../widgets/local_setup_views.dart' show eventTypeWord;
import '../widgets/setup_resume_banner.dart';
import '../widgets/workspace_readiness_card.dart' show readinessAreaLabel;

class AttentionScreen extends ConsumerWidget {
  const AttentionScreen({super.key});

  static const emptyKey = Key('attention-empty');
  static const listKey = Key('attention-list');

  static Key rowKeyFor(int index) => ValueKey('attention-row-$index');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(attentionProvider);
    // #2869 — an unfinished setup is the first thing a configurer attends to.
    final setup = setupResumeBannerFor(
        ref, ref.watch(currentWorkspaceProvider).value?.id,
        configures: ref.watch(myPermissionsProvider)
            .contains(WorkspacePermission.manageConfiguration));

    final body = AsyncReadBody<List<Attention>>(
      value: items,
      onRetry: () => ref.invalidate(attentionProvider),
      data: (list) => list.isEmpty
          // The empty state is an ANSWER, not an absence: it says
          // nothing needs you and gets out of the way, rather than
          // leaving an empty list to interpret. A failed read is not
          // this answer (#3061): it has its own, with a retry.
          ? EmptyState(
              key: emptyKey,
              icon: Icons.check_circle_outline,
              title: l10n.decisionSurfaceEmpty,
              subtitle: l10n.decisionSurfaceEmptyDetail,
            )
          // #4795 -- the decisions in a table at the desk, as lines on a phone; the ranked order stands.
          : RecordsTable<Attention>(
              key: listKey,
              tableId: 'attention',
              rows: list,
              keyOf: (item) => _rowKey(item.id),
              searchText: (item) => _attentionTitle(l10n, item),
              onOpen: (item) => AttentionRow.open(context, ref, item),
              empty: const SizedBox.shrink(),
              columns: [
                RecordColumn(
                  id: 'decision',
                  label: l10n.featureDecisionSurfaceTitle,
                  flex: 3,
                  hideable: false,
                  cell: (_, item) => Text(
                    _attentionTitle(l10n, item),
                    key: rowKeyFor(list.indexOf(item)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                RecordColumn(
                  id: 'about',
                  label: l10n.attentionColumnAbout,
                  flex: 3,
                  cell: (_, item) => AttentionAbout(item: item),
                ),
              ],
              cardBuilder: (_, item) => AttentionRow(
                key: rowKeyFor(list.indexOf(item)),
                item: item,
                inTable: true,
              ),
            ),
    );
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.featureDecisionSurfaceTitle,
      ),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: setup == null
            ? body
            : Column(children: [
                setup,
                const FormGap(),
                Expanded(child: body),
              ]),
      ),
    );
  }
}

/// The records table's key of a line, from its stable identity: a row keeps
/// its key when the lines above it come and go.
String _rowKey(AttentionId id) => '${id.source}/${id.kind}/${id.record}';

/// One line: the decision as a sentence in the reader's language, and
/// since when (#2326 — the provider's keys are never printed).
///
/// The line IS the button — the design forbids a detail page between a
/// person and the decision — so a tap opens the screen where it is made.
/// #2583 — the overview shows the same lines.
class AttentionRow extends ConsumerWidget {
  const AttentionRow({super.key, required this.item, this.inTable = false});

  final Attention item;

  /// A card of the records table, which opens the decision itself.
  final bool inTable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // English only where no localization is installed (a bare test app).
    final l10n = context.l10n;
    return ListTile(
      key: inTable ? null : const ValueKey('attention-chevron-right'),
      contentPadding: inTable ? null : EdgeInsets.zero,
      leading: Icon(_iconFor(item)),
      title: Text(_attentionTitle(l10n, item), style: theme.textTheme.bodyLarge),
      subtitle: AttentionAbout.saysAnything(item) ? AttentionAbout(item: item) : null,
      trailing: inTable ? null : const Icon(Icons.chevron_right),
      onTap: inTable ? null : () => AttentionRow.open(context, ref, item),
    );
  }

  /// What a tap on [item] does: opens the screen where its decision is made,
  /// or, for a part of the list that could not be read, reads that part
  /// again. The row's own tap and the desk table's open both call it.
  static void open(BuildContext context, WidgetRef ref, Attention item) {
    if (item.action == AttentionAction.retryRead) {
      retryAttention(ref, item);
      return;
    }
    unawaited(context.push(attentionRoute(item)));
  }

  static IconData _iconFor(Attention item) =>
      item.action == AttentionAction.retryRead ? Icons.sync_problem_outlined : _iconOfKind(item.kind);

  static IconData _iconOfKind(AttentionKind kind) => switch (kind) {
        AttentionKind.money => Icons.payments_outlined,
        AttentionKind.person => Icons.person_outline,
        AttentionKind.work => Icons.inventory_2_outlined,
        AttentionKind.month => Icons.receipt_long_outlined,
        AttentionKind.instance => Icons.dns_outlined,
        AttentionKind.configuration => Icons.tune_outlined,
      };
}

/// What a decision is about and since when: who, how much, which day. A
/// line whose age is not known says no "waiting since"; a part that could
/// not be read says how to read it again. Under each row of the list and of
/// the Overview.
class AttentionAbout extends ConsumerWidget {
  const AttentionAbout({super.key, required this.item});

  final Attention item;

  /// Whether [item] has anything to say under its title, so a row without
  /// it draws no empty line.
  static bool saysAnything(Attention item) =>
      item.action == AttentionAction.retryRead || item.about != null || item.waitingSince != null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (item.action == AttentionAction.retryRead) return Text(l10n.commonRetry);
    final format = appFormatOf(context);
    // #4825 -- a decision names its subject: who, how much, which day.
    final about = item.about;
    final waiting = switch (item.waitingSince) {
      final since? => l10n.attentionWaitingSince(format.dates(DateShape.date).format(format.wall(since))),
      null => '',
    };
    final subtitle = about == null
        ? waiting
        : [
            ref.watch(memberNamesProvider).value?[about.memberId] ?? '',
            if (about.amountMinor case final amount?)
              format.moneyIn(ref.watch(currentWorkspaceProvider).value?.currencyCode).formatMinor(amount),
            if (about.on case final on?) format.dates(DateShape.date).format(format.wall(on)),
            waiting,
          ].where((part) => part.isNotEmpty).join(' · ');
    return Text(subtitle);
  }
}

/// The sentence a line reads, in the reader's language.
String _attentionTitle(AppLocalizations l10n, Attention item) =>
    switch (item.action) {
      AttentionAction.decide =>
        l10n.attentionDecide(eventTypeWord(l10n, item.subject)),
      AttentionAction.admit => l10n.attentionAdmit(item.count),
      AttentionAction.issue => l10n.attentionIssue(item.count),
      AttentionAction.setUp => l10n.attentionSetUp(
          readinessAreaLabel(l10n, readinessAreaOf(item.subject)),
        ),
      AttentionAction.setUpStep =>
        l10n.attentionSetUp(l10n.setupStepTitle(item.subject)),
      AttentionAction.unblock => _unblockTitle(l10n, item),
      AttentionAction.confirmLanguage => l10n.attentionConfirmDocumentLanguage,
      AttentionAction.reviewReversals =>
        l10n.attentionReviewReversals(item.count),
      AttentionAction.invoicingTodo => _invoicingTodoTitle(l10n, item),
      AttentionAction.approvePurchases =>
        l10n.attentionApprovePurchases(item.count),
      AttentionAction.reviewSettlements =>
        l10n.attentionReviewSettlements(item.count),
      AttentionAction.reviewEInvoices =>
        l10n.attentionReviewEInvoices(item.count),
      AttentionAction.matchBankLines => l10n.attentionMatchBankLines(item.count),
      AttentionAction.fileVatReturns => l10n.attentionFileVatReturns(item.count),
      AttentionAction.reconnectAccounting =>
        l10n.attentionReconnectAccounting(item.count),
      AttentionAction.reorderStock => l10n.attentionReorderStock(item.count),
      AttentionAction.approveStockCounts =>
        l10n.attentionApproveStockCounts(item.count),
      AttentionAction.makeStockCounts =>
        l10n.attentionMakeStockCounts(item.count),
      AttentionAction.receiveTransfers =>
        l10n.attentionReceiveTransfers(item.count),
      AttentionAction.answerRightsRequests =>
        l10n.attentionAnswerRightsRequests(item.count),
      AttentionAction.answerLinkRequests =>
        l10n.attentionAnswerLinkRequests(item.count),
      AttentionAction.renewAssistantAccess =>
        l10n.attentionRenewAssistantAccess,
      AttentionAction.retryRead => _unreadTitle(l10n, item.subject),
    };

/// The sentence of a line saying how many switched-on features wait for the
/// prerequisite [Attention.subject] names. Apart from the table above, which
/// then stays a plain table of one sentence per action.
String _unblockTitle(AppLocalizations l10n, Attention item) =>
    l10n.attentionUnblock(
      item.count,
      featureName(
        l10n,
        WorkspaceFeature.values.asNameMap()[item.subject] ??
            WorkspaceFeature.values.first,
      ),
    );

/// The parts of money's work beyond the invoices, which name what could not
/// be read in a sentence of their own.
const _moneyParts = {
  'purchaseApprovals',
  'settlementReviews',
  'eInvoiceInbox',
  'bankLines',
  'vatReturns',
  'accountingConnections',
};

/// The parts of the stock's, the people's and the assistant's work, which
/// name what could not be read in a sentence of their own.
const _workParts = {
  'stockLow',
  'stockCounts',
  'stockCountTasks',
  'stockTransfers',
  'rightsRequests',
  'linkRequests',
  'assistantAccess',
};

/// The sentence of a row saying that [part] could not be read.
String _unreadTitle(AppLocalizations l10n, String part) =>
    _moneyParts.contains(part)
        ? l10n.attentionUnreadMoney(part)
        : _workParts.contains(part)
        ? l10n.attentionUnreadWork(part)
        : l10n.attentionUnread(part);

/// The sentence of an entry of the invoicing "To do": [Attention.subject]
/// names the entry by its kind, so the workspace needs no word of money's.
String _invoicingTodoTitle(AppLocalizations l10n, Attention item) =>
    switch (item.subject) {
      'shareReminders' => l10n.attentionShareReminders(item.count),
      'confirmPayments' => l10n.attentionConfirmPayments(item.count),
      'matchPayments' => l10n.attentionMatchPayments(item.count),
      'payOutRefunds' => l10n.attentionPayOutRefunds(item.count),
      'rejectedEInvoices' => l10n.attentionRejectedEInvoices(item.count),
      'issueDrafts' => l10n.attentionIssueDrafts(item.count),
      'keepOriginals' => l10n.attentionKeepOriginals(item.count),
      'creditNotes' => l10n.attentionIssueCreditNotes(item.count),
      // A kind this build does not word still names where it is done.
      _ => l10n.featureInvoicing,
    };

/// Where a tap takes the person: the screen where that decision is made.
/// Each route's own redirect handles a feature or permission that is off.
@visibleForTesting
String attentionRoute(Attention item) => item.route ?? _usualRoute(item.action);

/// The screen where [action] is usually done, for a line that names none:
/// a table of one address per action.
String _usualRoute(AttentionAction action) => switch (action) {
      AttentionAction.decide => '/events',
      AttentionAction.admit => '/members',
      AttentionAction.issue => '/invoicing/wizard',
      AttentionAction.setUp => '/workspace-settings',
      AttentionAction.setUpStep => '/setup',
      AttentionAction.unblock => '/features',
      AttentionAction.confirmLanguage => '/workspace-settings',
      AttentionAction.reviewReversals => '/money/payments',
      AttentionAction.invoicingTodo => '/invoices',
      AttentionAction.approvePurchases => '/money/purchases/approvals',
      AttentionAction.reviewSettlements => '/payment-config',
      AttentionAction.reviewEInvoices => '/einvoice-config',
      AttentionAction.matchBankLines => '/money/bank',
      AttentionAction.fileVatReturns => '/vat-declarations',
      AttentionAction.reconnectAccounting => '/money/accounting',
      AttentionAction.reorderStock => '/stock/reorder',
      AttentionAction.approveStockCounts => '/stock/counts',
      AttentionAction.makeStockCounts => '/stock/cycle-counts',
      AttentionAction.receiveTransfers => '/stock/transfers',
      AttentionAction.answerRightsRequests => '/members/privacy',
      AttentionAction.answerLinkRequests => '/settings/customer-links',
      AttentionAction.renewAssistantAccess => '/assistants/connect',
      // Never opened: a tap on this row reads the part again (AttentionRow.open).
      AttentionAction.retryRead => '/attention',
    };
