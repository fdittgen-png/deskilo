// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of What needs you, as the page and the Overview draw them: the
// summary, a heading per kind of work with its count, each line as the
// sentence a person reads and the screen its tap opens. Apart from the page
// itself, which only chooses between the list, the empty answer and a
// failed read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/attention.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/attention_providers.dart';
import '../../providers/attention_sources.dart' show attentionQuestionProvider;
import '../../providers/workspace_providers.dart';
import '../feature_names.dart';
import 'attention_leaver_row.dart';
import 'attention_stopped_words.dart';
import 'attention_unread_words.dart';
import 'local_setup_views.dart' show eventTypeWord;
import 'workspace_readiness_card.dart' show readinessAreaLabel;

/// A line's key from its stable identity: a row keeps its key when the lines
/// above it come and go.
String _rowKey(AttentionId id) => '${id.source}/${id.kind}/${id.record}';

/// The name of a kind of work, as its heading on the screen says it and a
/// screen reader says it before each of its lines.
String _kindLabel(AppLocalizations l10n, AttentionKind kind) =>
    switch (kind) {
      AttentionKind.money => l10n.attentionKindMoney,
      AttentionKind.moneyIn => l10n.attentionKindMoneyIn,
      AttentionKind.person => l10n.attentionKindPerson,
      AttentionKind.work => l10n.attentionKindWork,
      AttentionKind.month => l10n.attentionKindMonth,
      AttentionKind.instance => l10n.attentionKindInstance,
      AttentionKind.configuration => l10n.attentionKindConfiguration,
      AttentionKind.yours => l10n.attentionKindYours,
    };

/// The list of What needs you: a summary of how much waits, the parts that
/// could not be read, then one heading per kind of work with its count and
/// its lines, in the rank's order.
///
/// Its route declares the reading measure: the lines are sentences, and a
/// sentence stretched across a desk window is harder to read, not easier.
class AttentionSections extends StatelessWidget {
  const AttentionSections({super.key, required this.lines});

  /// The ranked lines, the parts not read among them.
  final List<Attention> lines;

  /// The key of the row of the [index]-th line of the ranked list.
  static Key rowKeyFor(int index) => ValueKey('attention-row-$index');

  /// The key of the summary above the list.
  static const summaryKey = ValueKey('attention-summary');

  /// The key of the heading of [kind].
  static Key headingKeyFor(AttentionKind kind) =>
      ValueKey('attention-kind-${kind.name}');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final work = workLinesOf(lines);
    final unread = unreadPartsOf(lines);
    // The outer key is the line's identity, so a row keeps its state when the
    // lines above it come and go; the inner one is its place in the ranked
    // list, the same index whichever heading the line stands under.
    Widget row(Attention line) => KeyedSubtree(
      key: ValueKey(_rowKey(line.id)),
      child: AttentionRow(
        key: rowKeyFor(lines.indexOf(line)),
        item: line,
      ),
    );
    return ListView(
          children: [
            if (work.isNotEmpty)
              Text(
                l10n.attentionSummary(work.length),
                key: summaryKey,
                style: theme.textTheme.titleMedium,
              ),
            // Said apart from the summary, so a count that misses a part is
            // never read as everything.
            if (unread.isNotEmpty) ...[
              Text(l10n.attentionSummaryUnread(unread.length)),
              for (final line in unread) row(line),
            ],
            for (final (kind, kindLines) in attentionByKind(lines)) ...[
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Semantics(
                  header: true,
                  label: l10n.attentionKindSpoken(
                    _kindLabel(l10n, kind),
                    kindLines.length,
                  ),
                  excludeSemantics: true,
                  child: Text(
                    l10n.attentionKindHeading(
                      _kindLabel(l10n, kind),
                      kindLines.length,
                    ),
                    key: headingKeyFor(kind),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
              for (final line in kindLines) row(line),
            ],
          ],
        );
  }
}

/// The Overview's share of What needs you: the first [shown] lines, how many of
/// all the tasks they are where some are left out, and the way to the others: the
/// button that opens the screen with every task or, where it cannot be opened,
/// one that shows the others here and leaves them out again.
class AttentionPreview extends StatefulWidget {
  const AttentionPreview({
    super.key,
    required this.lines,
    required this.opensAll,
  });

  /// The ranked lines.
  final List<Attention> lines;

  /// Whether the whole list can be opened: its screen is behind the decision
  /// surface's feature, and a button to a page that redirects is a lie.
  final bool opensAll;

  /// How many lines the Overview shows. A glance, not the list: past five
  /// lines the Overview would become the list and push its figures away.
  static const shown = 5;

  /// The key of the button that opens the whole list.
  static const allKey = ValueKey('overview-attention-all');

  /// The key of the button that shows the others here, and leaves them out again.
  static const moreKey = ValueKey('overview-attention-more');

  /// The key of the line saying how many of the tasks are shown.
  static const shownKey = ValueKey('overview-attention-shown');

  @override
  State<AttentionPreview> createState() => _AttentionPreviewState();
}

class _AttentionPreviewState extends State<AttentionPreview> {
  /// Whether the person asked to see the others here.
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lines = widget.lines;
    final left = widget.opensAll ? 0 : lines.length - AttentionPreview.shown;
    final open = _open && left > 0;
    final here = lines.take(open ? lines.length : AttentionPreview.shown).toList();
    // A part that could not be read has a row here and is not a task, so both
    // numbers count the lines of work only, as the menu entry does.
    final tasks = workLinesOf(lines).length;
    final shownTasks = workLinesOf(here).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shownTasks < tasks)
          Text(
            l10n.overviewAttentionShown(shownTasks, tasks),
            key: AttentionPreview.shownKey,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        for (final (i, item) in here.indexed)
          AttentionRow(key: ValueKey('overview-attention-$i'), item: item),
        if (widget.opensAll)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: AttentionPreview.allKey,
              onPressed: () => unawaited(context.push(Routes.attention)),
              child: Text(l10n.overviewAttentionAll(tasks)),
            ),
          )
        else if (left > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: MergeSemantics(
              child: Semantics(
                expanded: open,
                child: TextButton.icon(
                  key: AttentionPreview.moreKey,
                  onPressed: () => setState(() => _open = !open),
                  icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                  label: Text(open ? l10n.overviewAttentionFewer : l10n.overviewAttentionMore(left)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One line: the decision as a sentence in the reader's language, and
/// since when (#2326 — the provider's keys are never printed).
///
/// The line IS the button — the design forbids a detail page between a
/// person and the decision — so a tap opens the screen where it is made.
/// #2583 — the overview shows the same lines.
class AttentionRow extends ConsumerWidget {
  const AttentionRow({super.key, required this.item});

  final Attention item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // English only where no localization is installed (a bare test app).
    final l10n = context.l10n;
    if (item.leaver != null) return AttentionLeaverRow(item: item, onOpen: () => AttentionRow.open(context, ref, item));
    return ListTile(
      key: const ValueKey('attention-chevron-right'),
      contentPadding: EdgeInsets.zero,
      // The icon names the kind to a screen reader, which reads it with the
      // sentence and the age as one row: kind, sentence, count, since when.
      leading: Icon(
        _iconFor(item),
        semanticLabel: item.action == AttentionAction.retryRead
            ? null
            : _kindLabel(l10n, item.kind),
      ),
      title: Text(ref.watch(attentionQuestionProvider)(context, ref, item) ?? _attentionTitle(l10n, item, appFormatOf(context)), style: theme.textTheme.bodyLarge),
      subtitle: AttentionAbout.saysAnything(item) ? AttentionAbout(item: item) : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => AttentionRow.open(context, ref, item),
    );
  }

  /// What a tap on [item] does: opens the screen where its decision is made,
  /// or, for a part of the list that could not be read, reads that part
  /// again.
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
        AttentionKind.moneyIn => Icons.account_balance_wallet_outlined,
        AttentionKind.person => Icons.person_outline,
        AttentionKind.work => Icons.inventory_2_outlined,
        AttentionKind.month => Icons.receipt_long_outlined,
        AttentionKind.instance => Icons.dns_outlined,
        AttentionKind.configuration => Icons.tune_outlined,
        AttentionKind.yours => Icons.account_circle_outlined,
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
    // #4825 -- a decision names its subject: who, how much, which day; what its question says already is not said again.
    final about = item.about;
    final asked = ref.watch(attentionQuestionProvider)(context, ref, item) ?? '';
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
          ].where((part) => part.isNotEmpty && !asked.contains(part)).join(' · ');
    return Text(subtitle);
  }
}

/// The sentence a line reads, in the reader's language; [format] writes the
/// amount of a line that says one.
String _attentionTitle(AppLocalizations l10n, Attention item, AppFormat format) =>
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
      AttentionAction.settleClassPlaces => _openPlacesTitle(l10n, item, format),
      AttentionAction.reviewSettlements =>
        l10n.attentionReviewSettlements(item.count),
      AttentionAction.sayCustomerKinds => l10n.attentionSayCustomerKinds(item.count),
      AttentionAction.matchLeftOpen => l10n.paymentLeftOpen(item.subject, item.number),
      AttentionAction.reviewEInvoices =>
        l10n.attentionReviewEInvoices(item.count),
      AttentionAction.takeOverInvoices => _deliveredTitle(l10n, item, format),
      AttentionAction.matchBankLines => l10n.attentionMatchBankLines(item.count),
      AttentionAction.fileVatReturns => l10n.attentionFileVatReturns(item.count),
      AttentionAction.reconnectAccounting =>
        l10n.attentionReconnectAccounting(item.count),
      AttentionAction.reorderStock => l10n.attentionReorderStock(item.count),
      AttentionAction.approveStockCounts =>
        l10n.attentionApproveStockCounts(item.count),
      AttentionAction.makeStockCounts =>
        l10n.attentionMakeStockCounts(item.count),
      AttentionAction.staffSessions => l10n.attentionSessionsWithoutTeacher(item.count),
      AttentionAction.receiveTransfers => l10n.attentionReceiveTransfers(item.count),
      AttentionAction.answerRightsRequests => l10n.attentionAnswerRightsRequests(item.count),
      AttentionAction.answerLinkRequests => l10n.attentionAnswerLinkRequests(item.count),
      AttentionAction.takeOutOfGroup => leaverSentence(l10n, item.leaver, ''),
      AttentionAction.agreeToOtherServer => l10n.attentionOtherServerAgree,
      AttentionAction.checkOtherServerMessage => l10n.attentionOtherServerMessage,
      AttentionAction.askMovedPartner => l10n.partnerMovedSays(item.business, item.address),
      AttentionAction.invitePartnerAgain => l10n.attentionPartnerInvite(item.business),
      AttentionAction.answerOtherServerOrder => l10n.attentionOtherServerOrder(item.business),
      AttentionAction.checkOtherServerOrder => l10n.attentionOtherServerOrderCheck(item.business),
      AttentionAction.setLinkLimit => l10n.attentionLinkLimit(item.business),
      AttentionAction.answerOldRecords => l10n.attentionOldRecords(item.business),
      AttentionAction.renewAssistantAccess => l10n.attentionRenewAssistantAccess,
      AttentionAction.takeOfferedPlaces =>
        l10n.attentionTakeOfferedPlaces(item.count),
      AttentionAction.checkLostBookings =>
        l10n.attentionCheckLostBookings(item.count),
      AttentionAction.payMyDocuments => l10n.attentionPayMyDocuments(item.count),
      AttentionAction.answerMessageRequests =>
        l10n.attentionAnswerMessageRequests(item.count),
      AttentionAction.answerCardPayment ||
      AttentionAction.checkSaleSignature ||
      AttentionAction.sayWhetherMailArrived ||
      AttentionAction.tellClassYourself ||
      AttentionAction.deliverToAccountingAgain ||
      AttentionAction.askServerOperator => attentionStoppedTitle(l10n, item, format),
      AttentionAction.retryRead => attentionUnreadTitle(l10n, item.subject),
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

/// The sentence of the delivered invoices: the one there is with its number, its seller, its amount and its due day; how many
/// where there are several.
String _deliveredTitle(AppLocalizations l10n, Attention item, AppFormat format) {
  final d = item.document;
  if (d == null) return l10n.attentionLinkedInvoices(item.count);
  final amount = format.money(d.total.minor, currency: d.total.currency);
  if (d.isCredit) return l10n.attentionLinkedCredit(d.number, d.sender, amount);
  return switch (d.dueOn) {
    final due? => l10n.attentionLinkedInvoiceDue(d.number, d.sender, amount, format.dates(DateShape.monthDay).format(due)),
    null => l10n.attentionLinkedInvoice(d.number, d.sender, amount),
  };
}

/// The sentence of the class places nobody paid for: how many, and what they
/// owe together in their own currency.
String _openPlacesTitle(AppLocalizations l10n, Attention item, AppFormat format) =>
    l10n.attentionSettleClassPlaces(
      item.count,
      switch (item.owed) {
        final sum? => format.money(sum.minor, currency: sum.currency),
        null => '',
      },
    );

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
      'notIssued' => l10n.invoicingTodoNotIssued(item.count),
      'notThrough' => l10n.invoicingTodoNotThrough(item.count),
      'keepOriginals' => l10n.attentionKeepOriginals(item.count),
      'creditNotes' => l10n.attentionIssueCreditNotes(item.count),
      'invoiceRentals' => l10n.attentionInvoiceRentals(item.count),
      'goodsProofs' => l10n.attentionGoodsProofs(item.count),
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
      AttentionAction.invoicingTodo || AttentionAction.matchLeftOpen => '/invoices',
      AttentionAction.approvePurchases => '/money/purchases/approvals',
      AttentionAction.settleClassPlaces => Routes.sessionRoster,
      AttentionAction.reviewSettlements => '/payment-config',
      AttentionAction.sayCustomerKinds => Routes.moneyCustomers,
      AttentionAction.reviewEInvoices => '/einvoice-config',
      AttentionAction.takeOverInvoices => Routes.moneyPurchases,
      AttentionAction.matchBankLines => Routes.moneyBankToMatch,
      AttentionAction.fileVatReturns => '/vat-declarations',
      AttentionAction.reconnectAccounting => '/money/accounting',
      AttentionAction.reorderStock => '/stock/reorder',
      AttentionAction.approveStockCounts => '/stock/counts',
      AttentionAction.makeStockCounts => '/stock/cycle-counts',
      AttentionAction.staffSessions => Routes.openSessions,
      AttentionAction.receiveTransfers => '/stock/transfers',
      AttentionAction.answerRightsRequests => '/members/privacy',
      AttentionAction.answerLinkRequests => '/settings/customer-links',
      AttentionAction.takeOutOfGroup => '/workspace-settings',
      AttentionAction.agreeToOtherServer || AttentionAction.checkOtherServerMessage || AttentionAction.askMovedPartner || AttentionAction.invitePartnerAgain || AttentionAction.setLinkLimit => '/settings/customer-links',
      AttentionAction.answerOtherServerOrder || AttentionAction.checkOtherServerOrder => Routes.moneyOrders,
      AttentionAction.renewAssistantAccess => '/assistants/connect', AttentionAction.answerOldRecords => Routes.oldRecords,
      AttentionAction.takeOfferedPlaces => Routes.sessionBooking,
      AttentionAction.checkLostBookings => Routes.reserve,
      // The person's own pages: their sources name the address the personal
      // shell keeps them at, so these are only the legacy addresses.
      AttentionAction.payMyDocuments => Routes.accountActivity,
      AttentionAction.answerMessageRequests => '${Routes.me}?tab=messages',
      AttentionAction.answerCardPayment || AttentionAction.checkSaleSignature => Routes.tillReceipts,
      AttentionAction.sayWhetherMailArrived => '/invoices',
      AttentionAction.tellClassYourself => Routes.sessionRoster,
      AttentionAction.deliverToAccountingAgain => Routes.moneyAccounting,
      AttentionAction.askServerOperator => Routes.installationBusinesses,
      // Never opened: a tap on this row reads the part again (AttentionRow.open).
      AttentionAction.retryRead => '/attention',
    };
