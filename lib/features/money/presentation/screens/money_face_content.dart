// SPDX-License-Identifier: AGPL-3.0-or-later




import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/account_standing.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/money_face.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_face_controller.dart';
import '../../providers/money_queries_providers.dart' show ledgerLeftOut;
import '../widgets/account_card.dart';
import '../widgets/bill_view.dart';
import '../widgets/documents_face.dart';
import '../widgets/expense_schedule_sheet.dart';
import '../widgets/invoice_overview.dart';
import '../widgets/money_faces_view.dart';
import '../widgets/my_credits_table.dart';
import '../widgets/my_finances_link_card.dart';
import '../widgets/my_invoices_list.dart';
import '../widgets/negotiation_card.dart';
import '../widgets/statement_desk.dart';
import '../widgets/usage_face.dart';
import 'money_action_set.dart';
import 'money_screen_ops.dart';
import 'money_view_data.dart';

/// What each face of the Money tab holds (#720): the cards that come from
/// the same [BillView], one face at a time, and the actions placed under
/// them. The classic column uses the same pieces whole.
class MoneyFaceContent {
  MoneyFaceContent(
    this.context,
    this.ref, {
    required this.ops,
    required this.data,
    required this.actions,
  });

  final BuildContext context;
  final WidgetRef ref;
  final MoneyScreenOps ops;
  final MoneyViewData data;
  final MoneyActionSet actions;

  AppLocalizations get _l10n => context.l10n;

  bool get reportsOn => data.memberReportsOn;

  bool get usageReportOn => data.usageReportOn;

  /// #720 — one bill builder: the whole bill (face null) for the classic
  /// column and the PDF, one face at a time for the faces.
  bool get _atDesk =>
      WindowClass.of(context).index >= WindowClass.expanded.index;

  /// #3627 — the faces drawn as pages of their own at the desk. [occurrenceCards] and [exposure] as [cards] takes them.
  Map<MoneyFace, Widget> pages(List<Widget> occurrenceCards, InvoiceExposure? exposure) => {
    if (data.statement case final statement? when _atDesk)
      MoneyFace.statement: StatementDesk(
        statement: statement,
        currencyCode: data.currencyCode,
        // an account with rows this version cannot read is not shown line by line: what is missing would look counted
        entries: ledgerLeftOut(data.member?.id ?? '') == 0 ? data.ledger : null,
        // #4851 — the invoice decides the month, and the cards the phone
        // shows beside the bill are shown at the desk too.
        settlement: data.settlement,
        // #5222 -- the account across months beside the month's balance, and the way to its open invoices
        account: data.account,
        showAccount: true,
        onOpenInvoices: data.member == null
            ? null
            : () => ref.read(moneyFaceControllerProvider.notifier).show(MoneyFace.invoices),
        cards: [
          ...data.attemptsCard,
          if (data.account case final account? when account.isNotable)
            AccountCard(
                account: account,
                currencyCode: data.currencyCode,
                collapsible: true),
        ],
      ),
    if (_atDesk && data.member != null)
      MoneyFace.payments: _paymentsDesk(_payCards(occurrenceCards, exposure)),
    if (_atDesk && data.usageRecordsOn)
      MoneyFace.usage: UsageTable(period: ops.period),
    if (_atDesk && data.member != null)
      MoneyFace.invoices: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (actions.hasWorkspaceTools)
            MoneyWorkspaceTools(actions: actions.workspaceTools),
          Expanded(child: MyInvoicesTable(memberId: data.member!.id)),
        ],
      ),
  };

  /// The width of one card of what is owed above the payments table at the desk.
  static const double _owedCardWidth = 380;

  /// The most height what is owed takes above the payments table at the desk; more scrolls within it.
  static const double _owedMaxHeight = 320;

  /// #4856 -- the desk's Payments: what is owed and how to pay it ([owed]: the overdue call-out, the online attempts,
  /// the month's balance with the payment instructions and Pay online) above the payments table, side by side as wide
  /// cards, so the table keeps the page's whole width (the desk guard's table share).
  Widget _paymentsDesk(List<Widget> owed) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _compactTools([
        actions.recordPayment,
        ?actions.buyPackage,
        ...actions.requestButtons,
        ...actions.purchaseButtons,
      ]),
      const SizedBox(height: AppSpacing.md),
      if (owed.isNotEmpty) ...[
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _owedMaxHeight),
          child: SingleChildScrollView(
            key: const ValueKey('money-payments-owed'),
            child: Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.md,
              children: [for (final card in owed) SizedBox(width: _owedCardWidth, child: card)],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      Expanded(
        child: MyCreditsTable(
          ledger: data.ledger,
          memberId: data.member!.id,
          currencyCode: data.currencyCode,
        ),
      ),
    ],
  );

  /// The Payments face's cards: what is overdue across the member's invoices ([exposure]), the online attempts, the
  /// occurrences awaiting the member, and the month's bill as the Payments face shows it (balance, how to pay).
  List<Widget> _payCards(List<Widget> occurrenceCards, InvoiceExposure? exposure) => [
    if (exposure != null && exposure.overdue.isNotEmpty) ...[
      OverdueBanner(exposure: exposure),
      const SizedBox(height: AppSpacing.sm),
    ],
    ...data.attemptsCard,
    ...occurrenceCards,
    if (data.statement != null) ...[
      moneySectionLabel(context, _l10n.moneySectionPay),
      bill(MoneyFace.payments),
    ],
  ];

  /// The face's tools as one compact row: the buttons keep their meaning,
  /// not the phone's 56 dp height, and wrap rather than push the table.
  Widget _compactTools(List<Widget> tools) => Theme(
    data: Theme.of(context).copyWith(
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      ),
    ),
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: tools,
    ),
  );

  Widget bill(MoneyFace? face) => BillView(
        statement: data.statement!,
        ledger: data.ledger,
        pendingMoneyEvents: data.pendingEvents,
        currencyCode: data.currencyCode,
        memberId: data.member?.id ?? '',
        nowPeriod: ops.nowPeriod,
        // #155 — how-to-pay card on an outstanding balance.
        paymentInstructions: data.paymentInstructions,
        // 0043 — online-payment button, gated by the feature flag.
        onlinePaymentsEnabled:
            data.onlinePaymentsOn,
        onPayOnline: ops.payOnline,
        settlement: data.settlement,
        standing: accountStandingOf(data.account),
        face: face,
      );

  /// #767 — a due occurrence is PRESENTED, never silently booked: one card
  /// per awaiting/rejected occurrence, on top of the Payments face. A list
  /// that could not be read says so there and offers the same read again; the
  /// rest of the page stays.
  List<Widget> occurrenceCards() {
    final workspace = data.workspace;
    if (!data.scheduledExpensesOn || workspace == null) return const <Widget>[];
    ref.watch(expenseScheduleSweepProvider(workspace.id));
    final occurrences = expenseOccurrencesProvider(workspace.id);
    final read = ref.watch(occurrences);
    if (read.hasError) {
      return <Widget>[
        moneySectionLabel(context, _l10n.scheduledAwaitingTitle),
        ReadFailureBanner(
          error: read.error!,
          onRetry: () => ref.invalidate(occurrences),
          retryKey: const ValueKey('occurrences-retry'),
        ),
        const SizedBox(height: AppSpacing.sm),
      ];
    }
    final mine = read.settled;
    // Still reading: nothing is claimed yet.
    if (mine == null) return const <Widget>[];
    // #4857 -- "awaiting you": the viewer's own occurrences only; the read answers a manager with everyone's.
    final me = data.member?.id;
    final awaiting = [
      for (final o in mine)
        if (o.memberId == me &&
            (o.status == OccurrenceStatus.awaitingMember ||
                o.status == OccurrenceStatus.rejected))
          o,
    ];
    if (awaiting.isEmpty) return const <Widget>[];
    return <Widget>[
      moneySectionLabel(context, _l10n.scheduledAwaitingTitle),
      for (final o in awaiting) ExpenseOccurrenceCard(o, data.currency),
      const SizedBox(height: AppSpacing.sm),
    ];
  }

  /// The classic column's bill side: the account position, the online
  /// attempts and the whole bill.
  List<Widget> billChildren() {
    final account = data.account;
    return [
      if (account != null && account.isNotable) ...[
        AccountCard(account: account, currencyCode: data.currencyCode),
        const SizedBox(height: AppSpacing.sm),
      ],
      ...data.attemptsCard,
      if (data.statement != null) bill(null),
    ];
  }

  /// The classic column's actions, grouped by meaning (#486 UX): what pays,
  /// what asks, what documents.
  List<Widget> actionChildren(List<Widget> occurrenceCards) {
    Widget sectionLabel(String text) => moneySectionLabel(context, text);
    final buyPackage = actions.buyPackage;
    return <Widget>[
      ...occurrenceCards,
      sectionLabel(_l10n.moneySectionPay),
      actions.recordPayment,
      if (buyPackage != null) ...[const SizedBox(height: AppSpacing.sm), buyPackage],
      sectionLabel(_l10n.moneySectionRequests),
      MoneyActionGrid(actions.requestButtons),
      if (actions.purchaseButtons.isNotEmpty) ...[
        sectionLabel(_l10n.moneySectionPurchases),
        MoneyActionGrid(actions.purchaseButtons),
      ],
      sectionLabel(_l10n.moneySectionDocuments),
      for (final tile in actions.workspaceTools) ...[
        tile,
        const SizedBox(height: AppSpacing.sm),
      ],
      // #494 — member self-service reports: the standing financial
      // agreement and the month's payments, viewable/downloadable/
      // shareable without asking anyone. Gated by memberReports (#502).
      if (reportsOn)
        DocumentsFaceActions(
          onAgreement: () => ops.memberDoc('agreement'),
          onPaymentsReport: () => ops.memberDoc('payments'),
          onUsageReport: usageReportOn ? () => ops.memberDoc('usage') : null,
          onStatementPdf: null,
          showDocumentLibrary: false,
        ),
    ];
  }

  /// The cards of every face. [exposure] is what is open and overdue across
  /// MY invoices, judged by the workspace's own payment term (#726).
  Map<MoneyFace, List<Widget>> cards(
    List<Widget> occurrenceCards,
    InvoiceExposure? exposure,
  ) {
    final account = data.account;
    final statement = data.statement;
    final member = data.member;
    return {
      MoneyFace.statement: [
        ...data.attemptsCard,
        // #3627 — at the desk the month is a dashboard over its lines.
        if (statement != null && !_atDesk) bill(MoneyFace.statement),
        if (account != null && account.isNotable) ...[
          const SizedBox(height: AppSpacing.sm),
          AccountCard(
              account: account,
              currencyCode: data.currencyCode,
              collapsible: true),
        ],
      ],
      MoneyFace.payments: _payCards(occurrenceCards, exposure),
      MoneyFace.invoices: [
        if (actions.hasWorkspaceTools)
          MoneyWorkspaceTools(actions: actions.workspaceTools),
        if (exposure != null) ...[
          InvoiceSummaryCard(exposure: exposure),
          const SizedBox(height: AppSpacing.sm),
          MyInvoicesList(memberId: member?.id ?? '', exposure: exposure),
        ],
      ],
      // #833 — the month's bookings and what each of them costs. The face
      // is always in the tab strip; the flag decides whether it has
      // anything to say, so turning it off never leaves a dead tab.
      MoneyFace.usage: [
        // #873 — the month's consumption as a letter, from this face too.
        if (usageReportOn)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton.icon(
              key: const ValueKey('usage-report-button-face'),
              onPressed: () => ops.memberDoc('usage'),
              icon: const Icon(Icons.insights_outlined),
              label: Text(_l10n.usageReportButton),
            ),
          ),
        if (data.usageRecordsOn)
          UsageFace(period: ops.period),
      ],
      MoneyFace.documents: [
        // the prices can be a long list: at the desk the reports stand above it, in sight
        if (_atDesk) ..._reports(),
        if (_atDesk) const SizedBox(height: AppSpacing.md),
        if (data.priceNegotiationsOn &&
            member != null)
          NegotiationCard(memberId: member.id, currency: data.currency),
      ],
    };
  }

  /// The actions under each face.
  Map<MoneyFace, List<Widget>> faceActions() {
    final buyPackage = actions.buyPackage;
    final workspace = data.workspace;
    Widget financesLink() => MyFinancesLinkCard(
          workspaceId: workspace?.id,
          workspaceName: workspace?.name,
        );
    return {
      MoneyFace.statement: const [],
      MoneyFace.payments: [
        const SizedBox(height: AppSpacing.sm),
        actions.recordPayment,
        if (buyPackage != null) ...[const SizedBox(height: AppSpacing.sm), buyPackage],
        moneySectionLabel(context, _l10n.moneySectionRequests),
        MoneyActionGrid(actions.requestButtons),
        if (actions.purchaseButtons.isNotEmpty) ...[
          moneySectionLabel(context, _l10n.moneySectionPurchases),
          MoneyActionGrid(actions.purchaseButtons),
        ],
        financesLink(),
      ],
      MoneyFace.invoices: [financesLink()],
      MoneyFace.usage: const [],
      MoneyFace.documents: _atDesk ? const [] : _reports(),
    };
  }

  /// The reports a member makes for the month, and the way to the document library.
  List<Widget> _reports() {
    final statement = data.statement;
    return [
      // #3627 — at the desk the reports are a tool row that names the
      // month they are made for (the month in the address).
      if (_atDesk)
        Text(
          _l10n.moneyReportsForMonth(
            appFormatOf(context).dates(DateShape.monthYear).format(ops.month),
          ),
          key: const ValueKey('money-reports-month'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      DocumentsFaceActions(
        inRow: _atDesk,
        onAgreement: reportsOn ? () => ops.memberDoc('agreement') : null,
        onPaymentsReport: reportsOn ? () => ops.memberDoc('payments') : null,
        onUsageReport: usageReportOn ? () => ops.memberDoc('usage') : null,
        onStatementPdf:
            data.pdfExportOn &&
                    statement != null
                ? () => ops.exportBill(statement)
                : null,
        showDocumentLibrary: data.documentsOn,
      ),
    ];
  }
}
