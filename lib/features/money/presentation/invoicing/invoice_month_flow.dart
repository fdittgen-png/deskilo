// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-e -- "Invoice the month": the customers with something to invoice,
// ticked by default, ONE filled action that issues them, and a result page
// that says exactly what happened. Three taps from the home: Review, Issue,
// Done. A button carries its own progress and locks while it works; nothing
// full-screen waits.
//
// Before anything is ticked and issued, each listed customer is read once for
// what would stop their invoice (the existing dry run, `invoice_issue_readiness`):
// a customer with a gap is unticked, marked "Needs a fix" and gets a Fix; a gap
// that is the business's own is said ONCE, on top, with one Fix, and the bar
// waits. A read that fails leaves the row free: the server still refuses at
// issue time, in words, and the result page says so.
//
// Issuing uses the existing rules (`issueMonth` -> `InvoiceIssuance`): each
// customer once under its own request id, a lost answer looked up and never
// resent. The screens never claim a delivery: an issued invoice is in the
// customer's account (they are notified); no e-mail leaves the server.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/read_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/kit_action_button.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/select_row.dart';
import '../../../../core/ui/kit/two_line_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_invoice.dart';
import '../../application/issue_month.dart';
import '../../application/issue_month_readiness.dart';
import '../../domain/invoicing_wizard.dart';
import '../../domain/seller_facts.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show memberEmailsProvider, memberNameReads, memberNamesProvider;
import '../invoice_original_document.dart';
import '../invoice_proforma.dart';
import '../issue_judgement.dart';
import '../period_label.dart';
import '../screens/money_view_data.dart';
import '../was_member_text.dart';
import '../widgets/e_invoice_sheet.dart';
import '../widgets/einvoice_gaps_warning.dart';
import '../widgets/linked_delivery.dart';
import '../widgets/seller_facts_sheet.dart';
import 'invoice_month_parts.dart';
import 'invoice_month_result.dart';
import 'invoice_month_state.dart';

class InvoiceMonthFlow extends ConsumerStatefulWidget {
  const InvoiceMonthFlow({
    super.key,
    required this.period,
    required this.entries,
    required this.currency,
    required this.workspaceId,
    this.iban = '',
    required this.onFixCustomer,
    required this.onFixBusiness,
  });

  /// The month being invoiced, `yyyy-MM`.
  final String period;

  /// The customers with something to invoice, as the overview reads them.
  final List<ToInvoiceEntry> entries;

  /// The business's currency code: amounts are never summed across any other.
  final String currency;

  /// The business whose month is invoiced.
  final String workspaceId;

  /// #4105 — the account the business is paid on: a channel may need it.
  final String iban;

  /// Opens the place where a customer's billing details are completed; the
  /// list reads that customer again when it returns.
  final Future<void> Function(String memberId) onFixCustomer;

  /// Opens the place where the business's own details are completed; every
  /// customer is read again when it returns.
  final Future<void> Function() onFixBusiness;

  @override
  ConsumerState<InvoiceMonthFlow> createState() => _InvoiceMonthFlowState();
}

class _InvoiceMonthFlowState extends ConsumerState<InvoiceMonthFlow> {
  late final MonthFlowState _state = MonthFlowState([
    for (final e in widget.entries) e.memberId,
  ]);

  /// #4945 -- each customer's name as last read: the overview's, or the one given since (a repair).
  Map<String, String> _names = const {};

  /// Who left keeps the name their invoice carries: the list of members may hold none, or one that was to go.
  String _nameOf(ToInvoiceEntry e) => ((e.wasMember == null ? _names[e.memberId] : null) ?? e.name).trim();

  /// #4945 -- each row's name, identifiable when two customers share one: by their e-mail (an administrator reads
  /// them; until they are read, or without them, by their place among those sharing the name). Watched in build.
  Map<String, String> get _shown => identifiableNames(
    [for (final e in widget.entries) e.memberId],
    (id) => _nameOf(widget.entries.firstWhere((e) => e.memberId == id)),
    ref.watch(memberEmailsProvider).value ?? const {}, // empty-ok: the place tells them apart until read
  );

  @override
  void initState() {
    super.initState();
    _state.unnamedAre({for (final e in widget.entries) if (e.name.trim().isEmpty) e.memberId});
    unawaited(_read([for (final e in widget.entries) e.memberId]));
  }

  /// #4945 -- the names read again (after a repair): a customer still without one stays unticked and unissued.
  Future<void> _readNames() async {
    memberNameReads.forEach(ref.invalidate);
    final names = await ref.read(memberNamesProvider.future);
    if (!mounted) return;
    _names = names;
    _state.unnamedAre({for (final e in widget.entries) if (_nameOf(e).isEmpty) e.memberId});
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  InvoiceIssuance get _issuance => InvoiceIssuance(
    ref.read(invoiceCommandsProvider),
    ref.read(invoiceQueriesProvider),
    ref.read(invoiceActionCommandsProvider),
  );

  /// Rows render at once; their status fills in as each read answers.
  Future<void> _read(List<String> memberIds) {
    final read = _state.readingAgain(memberIds);
    return readMonthReadiness(
      // #4105 -- the essentials, and what each e-invoice will need.
      judge: (id) => judgeIssue(
        ref,
        widget.workspaceId,
        (
          memberId: id,
          period: widget.period,
          kind: InvoiceKind.full,
          replacesId: null,
          correctionReason: '',
        ),
        iban: widget.iban,
      ),
      memberIds: memberIds,
      onEach: (id, readiness) {
        if (mounted) _state.readinessArrived(id, readiness, read: read); // #4948 a stale answer is dropped
      },
    );
  }

  Future<void> _fixCustomer(String memberId) async {
    await widget.onFixCustomer(memberId);
    if (mounted) await _readNames();
    if (mounted) await _read([memberId]);
  }

  /// #4105 -- what this customer's e-invoice will still need; a warning.
  Widget _gapsCaption(AppLocalizations l10n, String memberId) {
    final gaps = _state.readiness.customerGaps(memberId);
    if (gaps.isEmpty) return const SizedBox.shrink();
    return Text(
      l10n.invoiceMonthEInvoiceGapsLine(
        [for (final g in gaps) channelGapText(l10n, g)].join(', '),
      ),
      key: ValueKey('invoice-month-gaps-$memberId'),
    );
  }

  /// #4948 -- a check still running or failed says so: that customer is not in the run.
  Widget _checkCaption(AppLocalizations l10n, String memberId) => _state.isChecking(memberId)
      ? Text(l10n.invoiceMonthChecking, key: ValueKey('invoice-month-checking-$memberId'))
      : _state.isUnchecked(memberId)
      ? Text(l10n.invoiceMonthNotChecked, key: ValueKey('invoice-month-unchecked-$memberId'))
      : _gapsCaption(l10n, memberId);

  /// The facts the short sheet can ask are entered here, over the flow; the others on their own page.
  Future<void> _fixBusiness(List<String> missing) async {
    await (sellerFactsCanAnswer(missing)
        ? showSellerFactsSheet(context, MoneyViewData.storedSeller(ref), missing)
        : widget.onFixBusiness());
    if (mounted) await _read([for (final e in widget.entries) e.memberId]);
  }

  Future<void> _issue() async {
    // #4945, #4948 -- only named customers whose check answered ready, in the order the list shows them. Taken once, and
    // the page is locked before the bills are read again: whoever is issued is whoever was read.
    final going = {for (final e in widget.entries) if (_state.isSelected(e.memberId)) e.memberId: e.kind};
    if (going.isEmpty || _state.busy) return;
    _delivery = LinkedDeliveryRun(ref, context, _straight, widget.workspaceId);
    _state.started();
    if (!await _stillAsReviewed([...going.keys])) {
      if (mounted) _state.stopped();
      return;
    }
    final report = await issueMonth(
      issuance: _issuance,
      workspaceId: widget.workspaceId,
      period: widget.period,
      members: going,
      onProgress: _progress,
    );
    _finish(report);
  }

  /// #4949 -- the month is issued as it was reviewed, or not at all: the month to close is read again, and when it
  /// moved, or a ticked customer's amount or remaining part changed, nothing is issued and the person is told to read
  /// the month again. A read that fails issues nothing either, and says so with Try again.
  Future<bool> _stillAsReviewed(List<String> ticked) async {
    final l10n = context.l10n;
    final InvoicingOverview now;
    try {
      now = await overviewAtIssue(ref, widget.workspaceId, widget.period, ticked);
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'month review read failed', error: e, stackTrace: st);
      if (mounted) {
        AppSnack.error(
          context,
          switch (classifyReadFailure(e)) {
            ReadFailure.transient => l10n.readStateOffline,
            ReadFailure.denied => l10n.readStateDenied,
            ReadFailure.other => l10n.readStateFailed,
          },
          action: SnackBarAction(key: const ValueKey('invoice-month-review-retry'), label: l10n.commonRetry, onPressed: _issue),
        );
      }
      return false;
    }
    if (!mounted) return false;
    MonthLine line(ToInvoiceEntry e) => (totalCents: e.totalCents, kind: e.kind);
    final change = monthReviewChange(
      reviewedPeriod: widget.period,
      reviewed: {for (final e in widget.entries) e.memberId: line(e)},
      currentPeriod: now.period,
      current: {for (final e in now.toInvoice) e.memberId: line(e)},
      ticked: ticked,
    );
    if (!change.periodMoved && change.changed.isEmpty) return true;
    AppSnack.error(context, l10n.invoiceMonthChangedSinceReview);
    return false;
  }

  Future<void> _retry() async {
    final report = _state.report;
    if (report == null || _state.busy) return;
    _state.started();
    _finish(
      await retryNotDone(
        issuance: _issuance,
        report: report,
        onProgress: _progress,
      ),
    );
  }

  /// The run goes on if the person leaves; its progress then has no one to
  /// tell.
  void _progress(String memberId, MonthLineProgress p) {
    if (mounted) _state.progress(memberId, p);
  }

  void _finish(MonthIssueReport report) {
    unawaited(_delivery?.deliver({for (final m in report.issued) m: ?report.invoiceOf(m)}));
    ref
      ..invalidate(invoicesProvider)
      ..invalidate(invoicingOverviewProvider);
    if (!mounted) return;
    _state.finished(report);
    // #3853 — the originals of the invoices just issued, in the same flow.
    unawaited(InvoiceDocumentFlow(context, ref).keep([
      for (final member in report.issued) ?report.invoiceOf(member),
    ]));
  }

  Future<void> _proforma(String memberId) async {
    final invoice = await proformaForMonth(ref, memberId: memberId, period: widget.period);
    if (!mounted || invoice == null) return;
    await shareProforma(context, ref, invoice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: _state,
      builder: (context, child) => PopScope(
        // Issuing is running: leaving would hide what it did.
        canPop: !_state.busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            AppSnack.info(context, l10n.invoiceMonthLeaveBlocked);
          }
        },
        child: child!,
      ),
      child: Scaffold(
        appBar: pageBar(context,
          title: l10n.invoiceMonthTitle(monthLabel(context, widget.period)),
        ),
        body: ListenableBuilder(
          listenable: _state,
          builder: (context, _) {
            final report = _state.report;
            return report == null ? _review(context) : _result(context, report);
          },
        ),
      ),
    );
  }

  // ── review ───────────────────────────────────────────────────────

  Widget _review(BuildContext context) {
    final l10n = context.l10n;
    final money = ref.watch(appFormatProvider).moneyIn(widget.currency);
    final business = _state.readiness.businessMissing;
    final free = [
      for (final e in widget.entries)
        if (_state.isEligible(e.memberId)) e,
    ];
    final chosen = [
      for (final e in widget.entries)
        if (_state.isSelected(e.memberId)) e,
    ];
    final total = chosen.fold<int>(0, (sum, e) => sum + e.totalCents);
    final amount = money.formatMinor(total);
    final allValue = chosen.isEmpty
        ? false
        : chosen.length == free.length
        ? true
        : null;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: AppSpacing.mdAll,
            children: [
              QuietLine(l10n.invoiceMonthNote, icon: Icons.info_outline),
              const SizedBox(height: AppSpacing.md),
              if (business.isNotEmpty) ...[
                MonthBusinessNotice(
                  text: l10n.invoiceMonthBusinessFix(
                    monthMissingWords(l10n, business),
                  ),
                  fixLabel: l10n.invoiceMonthFix,
                  onFix: _state.busy ? null : () => _fixBusiness(business),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              // #4105 -- what every e-invoice of the month will need from the
              // space itself: a warning, said once.
              if (_state.readiness.businessGaps.isNotEmpty) ...[
                EInvoiceGapsWarning(l10n: l10n, gaps: _state.readiness.businessGaps),
                const SizedBox(height: AppSpacing.md),
              ],
              KitLabel(
                l10n.invoiceMonthSelected(chosen.length, widget.entries.length, amount),
              ),
              if (_state.needsFixCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    l10n.invoiceMonthNeedsFixCount(_state.needsFixCount),
                    key: const ValueKey('invoice-month-needs-fix-count'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              if (_state.uncheckedCount > 0) // #4948 who this run leaves out, said before it starts
                Text(l10n.invoiceMonthUncheckedCount(_state.uncheckedCount), key: const ValueKey('invoice-month-unchecked-count')),
              const SizedBox(height: AppSpacing.sm),
              MonthAllRow(
                key: const ValueKey('invoice-month-all'),
                label: l10n.invoiceMonthAll,
                value: allValue,
                onTap: _state.busy || free.isEmpty
                    ? null
                    : () => _state.toggleAll(free.map((e) => e.memberId)),
              ),
              RowList(
                rows: [
                  for (final e in widget.entries)
                    Column(children: [
                      _line(context, e, money),
                      if (_state.isSelected(e.memberId))
                        LinkedDeliveryLine(workspaceId: widget.workspaceId, memberId: e.memberId, choice: _straight, enabled: !_state.busy),
                    ]),
                ],
              ),
            ],
          ),
        ),
        BottomActionBar(
          actions: [
            KitActionButton(
              key: const ValueKey('invoice-month-issue'),
              busy: _state.busy,
              onPressed: chosen.isEmpty || business.isNotEmpty ? null : _issue,
              label: _state.busy
                  ? l10n.invoiceMonthIssuing
                  : l10n.invoiceMonthIssue(chosen.length, amount),
            ),
          ],
        ),
      ],
    );
  }

  Widget _line(BuildContext context, ToInvoiceEntry e, MoneyFormat money) {
    final l10n = context.l10n;
    final fix = _state.needsFix(e.memberId);
    final issuing = _state.progressOf(e.memberId) == MonthLineProgress.issuing;
    return Row(
      key: ValueKey('invoice-month-line-${e.memberId}'),
      children: [
        Expanded(
          child: SelectRow(
            key: ValueKey('invoice-month-select-${e.memberId}'),
            selected: _state.isSelected(e.memberId),
            enabled: _state.isEligible(e.memberId), // #4948 only a verified customer can be ticked
            onChanged: _state.busy || !_state.isEligible(e.memberId)
                ? (_) {}
                : (on) => _state.toggle(e.memberId, on: on),
            title: _nameOf(e).isEmpty ? l10n.invoiceMissingBuyerName : nameWithWasMember(context, _shown[e.memberId]!, e.wasMember), // #4945 never blank, never twice
            caption: fix
                ? Text(
                    l10n.invoiceMonthNeedsFixLine(
                      monthMissingWords(l10n, _state.customerMissing(e.memberId)),
                    ),
                    key: ValueKey('invoice-month-status-${e.memberId}'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                : issuing
                ? Text(l10n.invoiceMonthIssuing)
                : _checkCaption(l10n, e.memberId),
            amount: money.formatMinor(e.totalCents),
          ),
        ),
        if (fix)
          TextButton(
            key: ValueKey('invoice-month-fix-${e.memberId}'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _state.busy ? null : () => _fixCustomer(e.memberId),
            child: Text(l10n.invoiceMonthFix),
          )
        else if (_state.isUnchecked(e.memberId))
          TextButton(
            key: ValueKey('invoice-month-check-again-${e.memberId}'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _state.busy ? null : () => _read([e.memberId]),
            child: Text(l10n.invoiceMonthCheckAgain),
          )
        else
          IconButton(
            key: ValueKey('invoice-month-proforma-${e.memberId}'),
            tooltip: l10n.invoiceMonthProforma,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            icon: const Icon(Icons.visibility_outlined),
            onPressed: _state.busy ? null : () => _proforma(e.memberId),
          ),
      ],
    );
  }

  /// Which linked customers get their invoice straight away, and the deliveries of the last press of Issue.
  final _straight = LinkedDeliveryChoice();
  LinkedDeliveryRun? _delivery;

  Widget _result(BuildContext context, MonthIssueReport report) =>
      MonthResultView(
        report: report,
        entries: widget.entries,
        currency: widget.currency,
        busy: _state.busy,
        onRetry: _retry,
        onFixCustomer: _fixCustomer,
        onFixBusiness: _fixBusiness,
      );
}
