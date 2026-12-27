// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the runs could not issue by themselves: each with the reason in words and the one step that puts it right.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/scoped_messenger.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_invoice.dart';
import '../../domain/billing_rules.dart';
import '../../providers/billing_invoice_sweep.dart';
import '../../providers/billing_run_overview_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../issue_judgement.dart';
import '../widgets/invoice_issue_runner.dart';
import 'customer_details_way.dart';
import 'invoice_month_parts.dart';
import 'invoicing_home.dart';
import 'invoicing_home_parts.dart';

/// The one step a row offers.
@visibleForTesting
enum NotIssuedStep { openCustomer, openBusiness, issue, askApproval, openPlannedExpenses, runAgain }

/// The step that puts [row] right. Who may not change the business ([mayFixBusiness]) issues by hand once its owner has
/// entered what is missing.
@visibleForTesting
NotIssuedStep notIssuedStepOf(NotIssued row, {required bool mayFixBusiness}) {
  if (row.memberId == null) return NotIssuedStep.runAgain;
  if (row.kind == NotIssuedKind.expenseSchedule) return NotIssuedStep.openPlannedExpenses;
  final byHand = switch (row.kind) {
    NotIssuedKind.subscription || NotIssuedKind.usage => NotIssuedStep.issue,
    NotIssuedKind.studioSubscription => NotIssuedStep.runAgain,
    _ => NotIssuedStep.openCustomer,
  };
  return switch (row.reason) {
    NotIssuedReason.customerDetailsMissing || NotIssuedReason.vatNumberUnverified => NotIssuedStep.openCustomer,
    NotIssuedReason.businessDetailsMissing when mayFixBusiness => NotIssuedStep.openBusiness,
    NotIssuedReason.approvalRequired when byHand == NotIssuedStep.issue => NotIssuedStep.askApproval,
    _ => byHand,
  };
}

/// Why [row] was not made, in words: the missing details named as the issue form names them.
String _reasonWords(AppLocalizations l, NotIssued row) => switch (row.reason) {
  NotIssuedReason.approvalRequired => l.notIssuedApproval,
  NotIssuedReason.issuingClosed => l.notIssuedClosed,
  NotIssuedReason.vatNumberUnverified => l.notIssuedVat,
  NotIssuedReason.businessDetailsMissing ||
  NotIssuedReason.customerDetailsMissing ||
  NotIssuedReason.invoiceDetailsMissing => l.notIssuedMissing(monthMissingWords(l, row.detail)),
  NotIssuedReason.refused => l.notIssuedRefused(row.detail.join(', ')),
  NotIssuedReason.serverFault => l.notIssuedFault(row.detail.join(', ')),
  NotIssuedReason.unknown => l.notIssuedOther,
};

/// What [row] is, in words.
String _kindWords(AppLocalizations l, NotIssued row) => switch (row.kind) {
  NotIssuedKind.subscription => l.notIssuedKindSubscription,
  NotIssuedKind.usage => l.notIssuedKindUsage,
  NotIssuedKind.studioSubscription => l.notIssuedKindStudio,
  NotIssuedKind.roomHire => l.notIssuedKindRoomHire,
  NotIssuedKind.expenseSchedule => l.notIssuedKindExpense,
  NotIssuedKind.invoiceRun => l.notIssuedKindRun,
  NotIssuedKind.unknown => l.notIssuedKindOther,
};

/// The question before one invoice is issued by hand: true when the person says yes.
@visibleForTesting
class NotIssuedConfirm extends StatelessWidget {
  const NotIssuedConfirm({super.key, required this.question});

  final String question;

  @override
  Widget build(BuildContext context) => AlertDialog(
    content: Text(question),
    actions: [
      TextButton(
        key: const ValueKey('not-issued-cancel'),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(context.l10n.commonCancel),
      ),
      FilledButton(
        key: const ValueKey('not-issued-confirm'),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(context.l10n.notIssuedIssue),
      ),
    ],
  );
}

/// Opens the list over the page, with its own messenger so that what it says is said there.
Future<void> showNotIssued(BuildContext context) => showAppDialog<void>(
  context: context,
  builder: (_) => const AppDialog.fullscreen(child: ScopedMessenger(child: NotIssuedList())),
);

/// The list: the invoices, then the planned expenses and the failed runs apart.
@visibleForTesting
class NotIssuedList extends ConsumerStatefulWidget {
  const NotIssuedList({super.key});

  @override
  ConsumerState<NotIssuedList> createState() => _NotIssuedListState();
}

class _NotIssuedListState extends ConsumerState<NotIssuedList> {
  /// A step runs: no second one starts beside it.
  bool _busy = false;

  /// The rows whose missing details are there now: they are issued by hand next.
  final _ready = <String>{};

  /// The month of [row] in words.
  String _month(NotIssued row) {
    final parts = row.period.split('-').map(int.tryParse).toList();
    if (parts.length != 2 || parts.contains(null)) return row.period;
    return appFormatOf(context).dates(DateShape.month).format(DateTime(parts[0]!, parts[1]!));
  }

  /// Runs the step of [row] and reads the list again, whatever came of it. [way] leads to the details of the customer.
  Future<void> _run(NotIssued row, NotIssuedStep step, CustomerDetailsWay way) async {
    setState(() => _busy = true);
    try {
      switch (step) {
        case NotIssuedStep.openCustomer:
          if (await _stillMissing(row)) {
            final workspace = ref.read(currentWorkspaceProvider).settled;
            if (!mounted || workspace == null) return;
            await openCustomerDetails(
              context,
              ref,
              way: way,
              workspaceId: workspace.id,
              memberId: row.memberId!,
              name: row.name,
            );
            await _stillMissing(row);
          }
        case NotIssuedStep.openBusiness:
          if (await _stillMissing(row)) {
            if (mounted) await context.push<void>(Routes.legalIdentity);
            await _stillMissing(row);
          }
        case NotIssuedStep.openPlannedExpenses:
          await context.push<void>(Routes.moneyRecurringCosts);
        case NotIssuedStep.issue || NotIssuedStep.askApproval:
          await _issue(row);
        case NotIssuedStep.runAgain:
          final workspace = ref.read(currentWorkspaceProvider).settled;
          if (workspace == null) return;
          await startBillingRunAgain(ref, workspace.id);
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'step of a not issued invoice failed', error: e, stackTrace: st);
      if (mounted) AppSnack.error(context, context.l10n.invoiceMonthNotIssued);
    } finally {
      if (mounted) {
        readRunsAgain(ref);
        setState(() => _busy = false);
      }
    }
  }

  /// Whether the invoice of [row] still lacks something. The reason in the list is that of the last run, so what was
  /// entered since is asked for here; once nothing is missing the row is issued by hand next.
  Future<bool> _stillMissing(NotIssued row) async {
    final workspace = ref.read(currentWorkspaceProvider).settled;
    final kind = _invoiceKind(row);
    if (!mounted || workspace == null || kind == null) return true;
    final judged = await judgeIssue(ref, workspace.id, (
      memberId: row.memberId!,
      period: row.period,
      replacesId: null,
      kind: kind,
      correctionReason: '',
    ));
    if (judged.missing.isNotEmpty) return true;
    if (mounted) setState(() => _ready.add(row.id));
    return false;
  }

  /// The kind of invoice [row] is issued as by hand; null for what is not issued from here.
  InvoiceKind? _invoiceKind(NotIssued row) => switch (row.kind) {
    NotIssuedKind.subscription => InvoiceKind.subscription,
    NotIssuedKind.usage => InvoiceKind.usage,
    _ => null,
  };

  /// Asks once, then issues [row] as by hand: held for approval where the business asks for one.
  Future<void> _issue(NotIssued row) async {
    final l = context.l10n;
    final kind = _invoiceKind(row);
    if (kind == null) return;
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (_) => NotIssuedConfirm(question: l.notIssuedConfirm(_month(row), row.name)),
    );
    if (yes != true || !mounted) return;
    final workspace = ref.read(currentWorkspaceProvider).settled;
    if (workspace == null) return;
    await runInvoiceIssue(
      context,
      InvoiceIssuance(
        ref.read(invoiceCommandsProvider),
        ref.read(invoiceQueriesProvider),
        ref.read(invoiceActionCommandsProvider),
      ),
      InvoiceIssueAttempt(
        workspaceId: workspace.id,
        memberId: row.memberId!,
        period: row.period,
        kind: kind,
        requestId: newRequestId(),
      ),
    );
    if (mounted) unawaited(savedTo(ref, const ['invoices']));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: pageBar(context, title: l.notIssuedTitle),
      body: switch (ref.watch(billingRunOverviewProvider)) {
        AsyncError() => Padding( // #4414 kept: the named source with its Try again
          padding: AppSpacing.mdAll,
          child: InvoicingFailedSource(
            source: InvoicingSource.notIssued,
            onRetry: () => readRunsAgain(ref),
          ),
        ),
        AsyncData(:final value) when value.isEmpty => Center(child: Text(l.notIssuedEmpty)),
        AsyncData(:final value) => _rows(l, value),
        _ => const LoadingView(),
      },
    );
  }

  /// The rows of [overview] under their headings.
  Widget _rows(AppLocalizations l, BillingRunOverview overview) {
    final month = ref.watch(invoicingOverviewProvider).settled;
    final beside = notIssuedBesideMonth(
      overview.notIssued,
      monthPeriod: month?.period,
      monthCustomers: {for (final e in month?.toInvoice ?? const <ToInvoiceEntry>[]) e.memberId},
    );
    final both = overview.notIssued.where((r) => !beside.contains(r)).firstOrNull;
    final heading = Theme.of(context).textTheme.titleMedium;
    return ListView(
      key: const ValueKey('not-issued-list'),
      padding: AppSpacing.mdAll,
      children: [
        for (final r in overview.notIssued) _row(l, r),
        if (both != null) Text(l.notIssuedInMonth(_month(both)), key: const ValueKey('not-issued-in-month')),
        if (overview.expenses.isNotEmpty) Text(l.notIssuedExpenses, style: heading),
        for (final r in overview.expenses) _row(l, r),
        if (overview.failedRuns.isNotEmpty) Text(l.notIssuedRuns, style: heading),
        for (final r in overview.failedRuns) _row(l, r),
      ],
    );
  }

  /// One row: who, what and which month, why, and its one button. Where nobody here can enter what is missing, the
  /// reason stands without one.
  Widget _row(AppLocalizations l, NotIssued row) {
    final mayFix = ref.watch(mayChangeLegalIdentityProvider);
    final step = _ready.contains(row.id) ? NotIssuedStep.issue : notIssuedStepOf(row, mayFixBusiness: mayFix);
    final what = l.dotPair(_kindWords(l, row), _month(row));
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    final way = step == NotIssuedStep.openCustomer && workspaceId != null
        ? customerDetailsWay(ref.watch, workspaceId, row.memberId!)
        : CustomerDetailsWay.page;
    final askOwner = row.reason == NotIssuedReason.businessDetailsMissing && !mayFix;
    return Padding(
      key: ValueKey('not-issued-${row.id}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.name.isEmpty ? what : row.name, style: Theme.of(context).textTheme.titleSmall),
          if (row.name.isNotEmpty) Text(what),
          Text(_reasonWords(l, row)),
          if (askOwner) Text(l.sellerFactsOwner),
          if (way != CustomerDetailsWay.none) FilledButton.tonal(
            key: ValueKey('not-issued-step-${row.id}'),
            onPressed: _busy ? null : () => unawaited(_run(row, step, way)),
            child: Text(switch (step) {
              NotIssuedStep.openCustomer => customerDetailsWayText(context, way, page: l.notIssuedCustomer),
              NotIssuedStep.openBusiness => l.notIssuedBusiness,
              NotIssuedStep.issue => l.notIssuedIssue,
              NotIssuedStep.askApproval => l.notIssuedAsk,
              NotIssuedStep.openPlannedExpenses => l.notIssuedPlanned,
              NotIssuedStep.runAgain => l.notIssuedAgain,
            }),
          ),
        ],
      ),
    );
  }
}
